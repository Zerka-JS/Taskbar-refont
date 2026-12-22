using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Threading;
using System.Windows.Forms;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace TaskbarRefont
{
    /// <summary>Une erreur dont le message est écrit pour l'utilisateur.</summary>
    class Echec : Exception
    {
        public Echec(string message) : base(message) { }
    }

    /// <summary>Un fichier officiel, reconnu à son empreinte : tout autre contenu est refusé.</summary>
    class Fichier
    {
        public string Nom, Url, Sha256;

        public byte[] Telecharger(Action<string, int> etape)
        {
            var contenu = new MemoryStream();
            Telecharger(contenu, etape);
            return contenu.ToArray();
        }

        public void Telecharger(Stream contenu, Action<string, int> etape)
        {
            string titre = "Téléchargement de " + Nom + "…";
            etape(titre, 0);
            for (int essai = 1; ; essai++)
            {
                try
                {
                    Recevoir(contenu, pourcent => etape(titre, pourcent));
                    break;
                }
                catch (Exception e)
                {
                    if (!(e is WebException) && !(e is IOException))
                        throw;
                    Journal.Noter(e.ToString());
                    if (essai == 4)
                        throw new Echec("Impossible de télécharger " + Nom + ". Vérifie ta connexion à Internet, puis réessaie.");
                    Thread.Sleep(2000 * essai);
                }
            }
            if (!Verifier(contenu))
                throw new Echec("Le fichier reçu pour " + Nom + " n'est pas celui attendu. Rien n'a été installé.");
        }

        /// <summary>Reçoit le fichier, en reprenant là où une coupure l'a arrêté.</summary>
        void Recevoir(Stream contenu, Action<int> avancement)
        {
            var demande = (HttpWebRequest)WebRequest.Create(Url);
            demande.UserAgent = "Installer/1.0";
            demande.Timeout = demande.ReadWriteTimeout = 30000;
            if (contenu.Length > 0)
                demande.AddRange(contenu.Length);
            using (var reponse = (HttpWebResponse)demande.GetResponse())
            using (var flux = reponse.GetResponseStream())
            {
                if (reponse.StatusCode != HttpStatusCode.PartialContent)
                    contenu.SetLength(0);
                contenu.Position = contenu.Length;
                long total = reponse.ContentLength < 0 ? -1 : contenu.Length + reponse.ContentLength;
                var bloc = new byte[81920];
                for (int lu; (lu = flux.Read(bloc, 0, bloc.Length)) > 0;)
                {
                    contenu.Write(bloc, 0, lu);
                    if (total > 0)
                        avancement((int)(100 * contenu.Length / total));
                }
                if (contenu.Length < total)
                    throw new IOException("Coupé à " + contenu.Length + " octets sur " + total + ".");
            }
        }

        public bool Verifier(Stream contenu)
        {
            contenu.Position = 0;
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(contenu)).Replace("-", "")
                    .Equals(Sha256, StringComparison.OrdinalIgnoreCase);
        }
    }

    static class Journal
    {
        public static readonly string Chemin =
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), @"Logs\Taskbar-refont.log");

        public static void Noter(string texte)
        {
            File.AppendAllText(Chemin, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + texte + Environment.NewLine);
        }
    }

    class Installation
    {
        const string VersionMod = "1.2.7";
        static readonly Version WindhawkMinimum = new Version(1, 7, 3);

        // Ces empreintes vont avec leur version : les changer ensemble.
        static readonly Fichier Setup = new Fichier
        {
            Nom = "Windhawk",
            Url = "https://github.com/ramensoftware/windhawk/releases/download/v1.7.3/windhawk_setup.exe",
            Sha256 = "5116cc1703384aac88b8d7a3b57f172aea5da32b6df7355fb2f8247d23813c8f"
        };
        static readonly Fichier ModDll = new Fichier
        {
            Nom = "MacOS Style Dock",
            Url = "https://mods.windhawk.net/mods/macos-style-dock/" + VersionMod + "_64.dll",
            Sha256 = "10e45673c7ee206dc9d25b75e721ff6913cb92122a03996e106f69cbba7cb224"
        };
        static readonly Fichier ModSource = new Fichier
        {
            Nom = "MacOS Style Dock",
            Url = "https://mods.windhawk.net/mods/macos-style-dock/" + VersionMod + ".wh.cpp",
            Sha256 = "473751713122fabe6e0c08e4727bd01e0f6979fcc9e70e29944518daf5dfbbbe"
        };

        // La barre doit être centrée. Recherche et Vue des tâches n'ont pas leur place dans un Dock.
        const string Explorateur = @"Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\";
        static readonly Dictionary<string, int> Barre = new Dictionary<string, int>
        {
            { Explorateur + "TaskbarAl", 1 },
            { Explorateur + "ShowTaskViewButton", 0 },
            { @"Software\Microsoft\Windows\CurrentVersion\Search\SearchboxTaskbarMode", 0 }
        };

        const string CleAvant = @"SOFTWARE\Taskbar-refont";

        readonly Action<string, int> etape;
        readonly Func<string, bool> confirmer;

        /// <param name="etape">Reçoit l'étape en cours et son avancement en %, ou -1 s'il est inconnu.</param>
        /// <param name="confirmer">Pose une question à l'utilisateur.</param>
        public Installation(Action<string, int> etape, Func<string, bool> confirmer)
        {
            this.etape = etape;
            this.confirmer = confirmer;
        }

        public static bool DejaFaite()
        {
            return LireAvant() != null;
        }

        /// <summary>Installe tout. Renvoie false si la barre n'a pas encore changé à la fin.</summary>
        public bool Installer()
        {
            etape("Vérification de ce PC…", -1);
            VerifierWindows();
            VerifierProgrammes();
            Windhawk windhawk = Windhawk.Trouver();
            if (windhawk != null)
                VerifierWindhawk(windhawk);

            // Tout est téléchargé et vérifié avant la première modification.
            byte[] setup = windhawk == null ? Setup.Telecharger(etape) : null;
            Version installe = windhawk == null ? null : windhawk.VersionMod();
            bool installerMod = installe == null || installe < new Version(VersionMod);
            byte[] dll = installerMod ? ModDll.Telecharger(etape) : null;
            byte[] source = installerMod ? ModSource.Telecharger(etape) : null;

            if (!DejaFaite())
                NoterAvant(windhawk);
            if (windhawk == null)
            {
                etape("Installation de Windhawk…", -1);
                LancerSetup(setup);
                windhawk = Windhawk.Trouver();
                if (windhawk == null)
                    throw new Echec("Windhawk ne s'est pas installé. Un antivirus l'a peut-être bloqué.");
            }

            etape("Application des réglages…", -1);
            ReglerBarre(Barre.ToDictionary(b => b.Key, b => (object)b.Value));
            if (installerMod)
                windhawk.InstallerMod(VersionMod, dll, source);
            // Une version plus récente du mod peut avoir des réglages de plus : on les garde.
            windhawk.EcrireReglages(ReglagesDuDock(), false);
            windhawk.ActiverMod(true);
            windhawk.Demarrer();
            return Attendre(windhawk, true, 180);
        }

        public void Retirer()
        {
            var avant = LireAvant();
            if (avant == null)
                throw new Echec("Il n'y a rien à retirer.");
            Windhawk windhawk = Windhawk.Trouver();
            var mod = avant["mod"] as Dictionary<string, object>;
            if (windhawk != null)
            {
                etape("Retour à la barre d'origine…", -1);
                if (mod != null)
                {
                    windhawk.EcrireReglages((Dictionary<string, object>)mod["reglages"], true);
                    windhawk.ActiverMod((bool)mod["actif"]);
                }
                else
                {
                    windhawk.ActiverMod(false);
                    if (!Attendre(windhawk, false, 60))
                        throw new Echec("Le mod ne s'arrête pas. Redémarre le PC, puis relance ce programme.");
                    windhawk.EffacerMod();
                    if (!RemettreMasquage((bool)avant["masquage"]))
                        throw new Echec("Le mod est retiré, mais Windows n'affiche pas encore sa barre. Redémarre le PC, puis relance ce programme.");
                }
            }
            ReglerBarre((Dictionary<string, object>)avant["barre"]);
            if (windhawk != null && !(bool)avant["windhawk"] && !windhawk.AutresMods())
            {
                etape("Désinstallation de Windhawk…", -1);
                windhawk.Desinstaller();
            }
            Windhawk.Machine().DeleteSubKeyTree(CleAvant, false);
            // Il arrive que la barre disparaisse encore pendant la désinstallation de Windhawk.
            if (mod == null && !RemettreMasquage((bool)avant["masquage"], true))
                throw new Echec("Tout est retiré, mais Windows n'affiche pas encore sa barre. Redémarre le PC pour la retrouver.");
        }

        // --- Vérifications ---

        void VerifierWindows()
        {
            VerifierProcesseur();
            int build = VersionWindows();
            if (build < 26100)
                throw new Echec("Il faut Windows 11 24H2 ou 25H2. Mets Windows à jour, puis réessaie.");
            if (build > 26200 && !confirmer("Ta version de Windows (build " + build + ") est plus récente que celles " +
                    "prévues par le mod, 24H2 et 25H2. La barre peut mal s'afficher.\n\nInstaller quand même ?"))
                throw new Echec("Installation annulée. Rien n'a été modifié.");
        }

        public static void VerifierProcesseur()
        {
            ushort processus, machine;
            if (!IsWow64Process2(Process.GetCurrentProcess().Handle, out processus, out machine) || machine != 0x8664)
                throw new Echec("Ce PC a un processeur ARM. L'installateur ne prend en charge que les PC Intel et AMD.");
        }

        public static int VersionWindows()
        {
            using (var k = Windhawk.Machine().OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion"))
                return int.Parse((string)k.GetValue("CurrentBuildNumber"));
        }

        static void VerifierProgrammes()
        {
            const string programmes = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";
            var bases = new[]
            {
                Windhawk.Machine(),
                RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry32),
                Utilisateur()
            };
            foreach (var racine in bases)
                using (var liste = racine.OpenSubKey(programmes))
                    foreach (string nom in liste == null ? new string[0] : liste.GetSubKeyNames())
                        using (var k = liste.OpenSubKey(nom))
                        {
                            string titre = k.GetValue("DisplayName") as string ?? "";
                            if (titre.StartsWith("ExplorerPatcher") || titre.StartsWith("StartAllBack"))
                                throw new Echec(titre + " modifie déjà la barre des tâches. Désinstalle-le, puis réessaie.");
                        }
        }

        static void VerifierWindhawk(Windhawk windhawk)
        {
            if (windhawk.Version < WindhawkMinimum)
                throw new Echec("Ton Windhawk (" + windhawk.Version + ") est trop ancien. Ouvre-le pour le mettre à jour, puis réessaie.");
            string[] incompatibles = windhawk.ModsIncompatibles();
            if (incompatibles.Length > 0)
                throw new Echec("Un autre mod modifie déjà la barre des tâches : " + string.Join(", ", incompatibles) +
                                ". Désactive-le dans Windhawk, puis réessaie.");
        }

        // --- Étapes ---

        static void LancerSetup(byte[] setup)
        {
            string dossier = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),
                                          "Temp", Path.GetRandomFileName());
            Directory.CreateDirectory(dossier);
            string exe = Path.Combine(dossier, "windhawk_setup.exe");
            try
            {
                File.WriteAllBytes(exe, setup);
                // Gardé ouvert, le fichier vérifié ne peut pas être remplacé avant d'être lancé.
                using (var verrou = new FileStream(exe, FileMode.Open, FileAccess.Read, FileShare.Read))
                {
                    if (!Setup.Verifier(verrou))
                        throw new Echec("L'installateur de Windhawk a été modifié. Rien n'a été lancé.");
                    using (var p = Process.Start(new ProcessStartInfo(exe, "/S /STANDARD") { UseShellExecute = false }))
                        if (!p.WaitForExit(300000) || p.ExitCode != 0)
                            throw new Echec("Windhawk ne s'est pas installé. Un antivirus l'a peut-être bloqué.");
                }
            }
            finally
            {
                try { Directory.Delete(dossier, true); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
        }

        static Dictionary<string, object> ReglagesDuDock()
        {
            using (var flux = Assembly.GetExecutingAssembly().GetManifestResourceStream("reglages.json"))
            using (var lecteur = new StreamReader(flux))
                return new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(lecteur.ReadToEnd());
        }

        /// <summary>Attend que le mod soit chargé dans l'Explorateur, ou qu'il en soit sorti.</summary>
        bool Attendre(Windhawk windhawk, bool charge, int secondes)
        {
            var delai = Stopwatch.StartNew();
            while (delai.Elapsed.TotalSeconds < secondes)
            {
                string etat = windhawk.Etat("mod-status");
                if (charge ? etat == "Loaded" : etat == null || etat == "Unloaded")
                    return true;
                if (charge)
                    etape((windhawk.Etat("mod-task") ?? "").Contains("symbols")
                        ? "Téléchargement des informations sur ta version de Windows…"
                        : "Transformation de la barre…", -1);
                Thread.Sleep(300);
            }
            return false;
        }

        // --- Réglages de la barre dans Windows ---

        /// <summary>
        /// Le registre de la personne devant l'écran : si elle a donné le mot de passe d'un autre
        /// compte pour lancer ce programme, HKEY_CURRENT_USER serait celui de cet autre compte.
        /// </summary>
        static RegistryKey Utilisateur()
        {
            return RegistryKey.OpenBaseKey(RegistryHive.Users, RegistryView.Registry64).OpenSubKey(CompteEcran(), true);
        }

        /// <summary>Le compte (SID) de la personne devant l'écran.</summary>
        public static string CompteEcran()
        {
            string sid = null;
            uint pid;
            IntPtr processus, jeton;
            GetWindowThreadProcessId(GetShellWindow(), out pid);
            if (pid != 0 && (processus = OpenProcess(0x1000, false, pid)) != IntPtr.Zero)
            {
                if (OpenProcessToken(processus, 8, out jeton))
                {
                    using (var identite = new WindowsIdentity(jeton))
                        sid = identite.User.Value;
                    CloseHandle(jeton);
                }
                CloseHandle(processus);
            }
            return sid ?? WindowsIdentity.GetCurrent().User.Value;
        }

        static Dictionary<string, object> LireBarre()
        {
            using (var utilisateur = Utilisateur())
                return Barre.Keys.ToDictionary(chemin => chemin, chemin =>
                {
                    using (var k = utilisateur.OpenSubKey(Path.GetDirectoryName(chemin)))
                        return k == null ? null : k.GetValue(Path.GetFileName(chemin));
                });
        }

        /// <summary>Une valeur null remet le réglage par défaut de Windows.</summary>
        static void ReglerBarre(Dictionary<string, object> valeurs)
        {
            using (var utilisateur = Utilisateur())
                foreach (var v in valeurs)
                    using (var k = utilisateur.CreateSubKey(Path.GetDirectoryName(v.Key)))
                        if (v.Value == null)
                            k.DeleteValue(Path.GetFileName(v.Key), false);
                        else
                            k.SetValue(Path.GetFileName(v.Key), v.Value, RegistryValueKind.DWord);
        }

        static bool MasquageAuto()
        {
            var barre = new BarreAppli { Taille = Marshal.SizeOf(typeof(BarreAppli)) };
            return (SHAppBarMessage(4 /* ABM_GETSTATE */, ref barre).ToUInt32() & 1) != 0;
        }

        /// <summary>
        /// Le mod se sert du masquage automatique de Windows et le remet en partant, sauf si la barre
        /// n'existe pas encore, juste après l'ouverture de la session : elle resterait alors masquée.
        /// Avec « place », attend aussi que la barre ait retrouvé sa place en bas de l'écran.
        /// </summary>
        static bool RemettreMasquage(bool voulu, bool place = false)
        {
            var barre = new BarreAppli { Taille = Marshal.SizeOf(typeof(BarreAppli)), Etat = new IntPtr(voulu ? 1 : 0) };
            var delai = Stopwatch.StartNew();
            var stable = Stopwatch.StartNew();
            var sansPlace = Stopwatch.StartNew();
            while (stable.ElapsedMilliseconds < 2000)
            {
                if (delai.ElapsedMilliseconds > 30000)
                    return false;
                if (FindWindow("Shell_TrayWnd", null) == IntPtr.Zero)
                {
                    stable.Restart();
                    sansPlace.Restart();
                }
                else if (MasquageAuto() != voulu)
                {
                    Journal.Noter("Masquage automatique remis comme avant.");
                    SHAppBarMessage(10 /* ABM_SETSTATE */, ref barre);
                    stable.Restart();
                }
                else if (place && !voulu && SystemInformation.WorkingArea.Height >= SystemInformation.PrimaryMonitorSize.Height)
                {
                    stable.Restart();
                    if (sansPlace.ElapsedMilliseconds > 5000)
                    {
                        // Un aller-retour du masquage fait recalculer sa place à l'Explorateur.
                        Journal.Noter("La barre n'a pas sa place à l'écran : l'Explorateur la recalcule.");
                        var masquee = new BarreAppli { Taille = barre.Taille, Etat = new IntPtr(1) };
                        SHAppBarMessage(10 /* ABM_SETSTATE */, ref masquee);
                        Thread.Sleep(500);
                        SHAppBarMessage(10 /* ABM_SETSTATE */, ref barre);
                        sansPlace.Restart();
                    }
                }
                Thread.Sleep(200);
            }
            return true;
        }

        // --- L'état du PC avant l'installation, pour pouvoir y revenir ---

        static void NoterAvant(Windhawk windhawk)
        {
            var reglages = windhawk == null ? null : windhawk.Reglages();
            var avant = new Dictionary<string, object>
            {
                { "windhawk", windhawk != null },
                { "mod", reglages == null ? null : new Dictionary<string, object>
                    { { "actif", windhawk.ModActif() }, { "reglages", reglages } } },
                { "barre", LireBarre() },
                { "masquage", MasquageAuto() }
            };
            using (var k = Windhawk.Machine().CreateSubKey(CleAvant))
                k.SetValue("Avant", new JavaScriptSerializer().Serialize(avant));
        }

        static Dictionary<string, object> LireAvant()
        {
            using (var k = Windhawk.Machine().OpenSubKey(CleAvant))
            {
                string json = k == null ? null : k.GetValue("Avant") as string;
                return json == null ? null : new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json);
            }
        }

        [StructLayout(LayoutKind.Sequential)]
        struct BarreAppli   // APPBARDATA
        {
            public int Taille;
            public IntPtr Fenetre;
            public uint Message, Bord;
            public int Gauche, Haut, Droite, Bas;
            public IntPtr Etat;
        }

        [DllImport("shell32.dll")]
        static extern UIntPtr SHAppBarMessage(uint message, ref BarreAppli barre);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr FindWindow(string classe, string titre);
        [DllImport("kernel32.dll")]
        static extern bool IsWow64Process2(IntPtr processus, out ushort type, out ushort machine);
        [DllImport("user32.dll")]
        static extern IntPtr GetShellWindow();
        [DllImport("user32.dll")]
        static extern uint GetWindowThreadProcessId(IntPtr fenetre, out uint pid);
        [DllImport("kernel32.dll")]
        static extern IntPtr OpenProcess(uint acces, bool heriter, uint pid);
        [DllImport("advapi32.dll")]
        static extern bool OpenProcessToken(IntPtr processus, uint acces, out IntPtr jeton);
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr objet);
    }
}
