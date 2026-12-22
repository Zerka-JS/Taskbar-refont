using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Principal;
using System.ServiceProcess;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32;

namespace TaskbarRefont
{
    /// <summary>
    /// Ubuntu avec le bureau niri et le Dock, à l'intérieur de Windows. Il vit dans sa propre
    /// distribution WSL, à côté de celles que la personne a peut-être déjà, qui ne sont pas touchées.
    /// </summary>
    class Ubuntu
    {
        public const string Nom = "Ubuntu-niri";
        const string Raccourci = "Ubuntu niri.lnk";

        // L'image officielle d'Ubuntu pour WSL. L'empreinte va avec la version : les changer ensemble.
        static readonly Fichier Image = new Fichier
        {
            Nom = "Ubuntu 26.04",
            Url = "https://releases.ubuntu.com/26.04.1/ubuntu-26.04.1-wsl-amd64.wsl",
            Sha256 = "48d56724b5c8e60f24893e83e73bbb58c60b3ca22fba3da977075420acd54104"
        };

        static readonly string Dossier = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Taskbar-refont");

        readonly Action<string, int> etape;

        public Ubuntu(Action<string, int> etape)
        {
            this.etape = etape;
        }

        public static bool Installe()
        {
            using (var liste = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Lxss"))
                return liste != null && liste.GetSubKeyNames().Any(nom =>
                {
                    using (var k = liste.OpenSubKey(nom))
                        return Nom.Equals(k.GetValue("DistributionName") as string, StringComparison.OrdinalIgnoreCase);
                });
        }

        /// <summary>Installe ou met à jour. Renvoie false s'il faut d'abord redémarrer Windows.</summary>
        public bool Installer()
        {
            etape("Vérification de ce PC…", -1);
            Installation.VerifierProcesseur();
            if (Installation.VersionWindows() < 22000)
                throw new Echec("Il faut Windows 11. Mets Windows à jour, puis réessaie.");
            if (Installation.CompteEcran() != WindowsIdentity.GetCurrent().User.Value)
                throw new Echec("Ubuntu s'installe pour un seul compte Windows, et tu as donné le mot de passe d'un autre. " +
                                "Ouvre la session d'un compte administrateur, puis relance ce programme.");
            if (!PreparerWsl())
                return false;

            Directory.CreateDirectory(Dossier);
            bool nouveau = !Installe();
            if (nouveau)
                Importer();
            try
            {
                foreach (string nom in new[] { "installer.sh", "bureau-niri.deb" })
                    Copier(nom);
                Preparer();
            }
            catch (Exception)
            {
                // Un Ubuntu à moitié prêt ne sert à rien ; un ancien, avec ses fichiers, reste.
                if (nouveau)
                    Wsl(null, "--unregister", Nom);
                throw;
            }
            // Au prochain démarrage d'Ubuntu, le nouveau compte et ses réglages sont pris en compte.
            Wsl(null, "--terminate", Nom);
            PoserRaccourcis();

            etape("Dernière vérification…", -1);
            if (Wsl(null, "-d", Nom, "--exec", "sh", "-c",
                    "for i in $(seq 40); do [ -S /mnt/wslg/runtime-dir/wayland-0 ] && exit 0; sleep .5; done; exit 1") != 0)
                throw new Echec("Ubuntu est installé, mais WSL ne peut pas afficher ses fenêtres. Ouvre un terminal, tape " +
                                "« wsl --update », puis ouvre « Ubuntu niri » depuis le menu Démarrer.");
            return true;
        }

        /// <summary>Efface cet Ubuntu et tout ce qu'il contient. WSL reste, d'autres programmes peuvent s'en servir.</summary>
        public void Retirer()
        {
            etape("Suppression d'Ubuntu…", -1);
            if (Installe() && Wsl(null, "--unregister", Nom) != 0)
                throw new Echec("Windows n'a pas pu supprimer Ubuntu. Redémarre le PC, puis réessaie.");
            foreach (string raccourci in Raccourcis())
                File.Delete(raccourci);
            if (Directory.Exists(Dossier))
                Directory.Delete(Dossier, true);
        }

        /// <summary>
        /// Ouvre le bureau, sans les droits d'administrateur de ce programme, et le met devant :
        /// Windows laisse sinon sa fenêtre derrière celle qui était active.
        /// </summary>
        public void Ouvrir()
        {
            etape("Le premier démarrage prend quelques secondes…", -1);
            Process.Start("explorer.exe", "\"" + Raccourcis().First() + "\"");
            for (int i = 0; i < 240; i++)
            {
                Thread.Sleep(250);
                IntPtr fenetre = FenetreDuBureau();
                if (fenetre == IntPtr.Zero)
                    continue;
                Thread.Sleep(1000);   // le temps qu'elle prenne sa taille
                SetForegroundWindow(fenetre);
                return;
            }
            throw new Echec("Ubuntu met trop de temps à s'ouvrir. Redémarre le PC, puis essaie le raccourci « Ubuntu niri » du bureau.");
        }

        static IntPtr FenetreDuBureau()
        {
            IntPtr trouvee = IntPtr.Zero;
            EnumWindows((fenetre, rien) =>
            {
                var classe = new StringBuilder(64);
                var titre = new StringBuilder(128);
                GetClassName(fenetre, classe, classe.Capacity);
                GetWindowText(fenetre, titre, titre.Capacity);
                // WSLg affiche les fenêtres de Linux dans des « RAIL_WINDOW », et peut ajouter le nom de la distribution au titre.
                if (IsWindowVisible(fenetre) && classe.ToString() == "RAIL_WINDOW" && titre.ToString().StartsWith("Ubuntu niri"))
                    trouvee = fenetre;
                return trouvee == IntPtr.Zero;
            }, IntPtr.Zero);
            return trouvee;
        }

        delegate bool VoirFenetre(IntPtr fenetre, IntPtr rien);
        [DllImport("user32.dll")] static extern bool EnumWindows(VoirFenetre voir, IntPtr rien);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr fenetre);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr fenetre);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr fenetre, StringBuilder texte, int taille);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr fenetre, StringBuilder texte, int taille);

        // --- WSL ---

        static string Chemin(string programme)
        {
            string recent = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "WSL", programme);
            return File.Exists(recent) ? recent : Path.Combine(Environment.SystemDirectory, programme);
        }

        /// <summary>Lance wsl.exe et renvoie son code. Chaque ligne va au journal, et à « ligne » si elle est donnée.</summary>
        static int Wsl(Action<string> ligne, params string[] options)
        {
            return Wsl(null, ligne, options);
        }

        static int Wsl(byte[] entree, Action<string> ligne, params string[] options)
        {
            var infos = new ProcessStartInfo(Chemin("wsl.exe"), string.Join(" ", options.Select(Guillemets)))
            {
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
                RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8
            };
            infos.EnvironmentVariables["WSL_UTF8"] = "1";   // sinon, wsl.exe écrit en UTF-16
            Journal.Noter("> wsl " + infos.Arguments);
            var verrou = new object();
            DataReceivedEventHandler lire = (s, e) =>
            {
                if (string.IsNullOrWhiteSpace(e.Data))
                    return;
                lock (verrou)
                {
                    if (!Avancement.IsMatch(e.Data))
                        Journal.Noter("  " + e.Data.TrimEnd());
                    if (ligne != null)
                        ligne(e.Data);
                }
            };
            using (var p = new Process { StartInfo = infos })
            {
                p.OutputDataReceived += lire;
                p.ErrorDataReceived += lire;
                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                try
                {
                    if (entree != null)
                        p.StandardInput.BaseStream.Write(entree, 0, entree.Length);
                    p.StandardInput.Close();
                }
                catch (IOException e)   // wsl.exe s'est arrêté avant d'avoir tout lu : son code le dira
                {
                    Journal.Noter(e.Message);
                }
                p.WaitForExit();
                if (p.ExitCode != 0)
                    Journal.Noter("  code " + p.ExitCode);
                return p.ExitCode;
            }
        }

        static string Guillemets(string option)
        {
            // Les règles de Windows : une barre oblique inverse compte double juste avant un guillemet.
            return option.Length > 0 && option.All(c => char.IsLetterOrDigit(c) || "-_./:~".IndexOf(c) >= 0) ? option
                : "\"" + Regex.Replace(option, @"(\\*)(""|$)", m => m.Groups[1].Value + m.Groups[1].Value +
                      (m.Groups[2].Length > 0 ? "\\\"" : "")) + "\"";
        }

        /// <summary>Active WSL s'il manque. Renvoie false s'il faut redémarrer.</summary>
        bool PreparerWsl()
        {
            Version version = VersionWsl();
            if (version == null)
            {
                etape("Installation de WSL, la partie de Windows qui fait tourner Linux…", -1);
                int code = Wsl(null, "--install", "--no-distribution");
                if (!VirtualisationPrete())
                {
                    if (code != 0 && code != 3010 && VersionWsl() == null)
                        throw new Echec("Windows n'a pas pu installer WSL. Mets Windows à jour, puis réessaie. Les détails sont dans " +
                                        Journal.Chemin + ".");
                    return false;
                }
                if ((version = VersionWsl()) == null)
                    throw new Echec("WSL ne répond pas. Redémarre le PC, puis réessaie.");
            }
            if (!VirtualisationPrete())
            {
                etape("Activation de la virtualisation de Windows…", -1);
                Wsl(null, "--install", "--no-distribution");
                return VirtualisationPrete();
            }
            if (version < new Version(2, 0))
            {
                etape("Mise à jour de WSL…", -1);
                if (Wsl(null, "--update") != 0)
                    throw new Echec("Windows n'a pas pu mettre WSL à jour. Vérifie ta connexion à Internet, puis réessaie.");
            }
            return true;
        }

        /// <summary>La version de WSL, ou null s'il n'est pas installé ou trop ancien pour la donner.</summary>
        static Version VersionWsl()
        {
            if (!File.Exists(Chemin("wsl.exe")))
                return null;
            Version version = null;
            int code = Wsl(ligne =>
            {
                Match m = Regex.Match(ligne, @"\d+\.\d+\.\d+");
                if (version == null && m.Success)
                    version = new Version(m.Value);
            }, "--version");
            return code == 0 ? version : null;
        }

        /// <summary>Ce service arrive avec la « plateforme de machine virtuelle », après un redémarrage.</summary>
        static bool VirtualisationPrete()
        {
            return ServiceController.GetServices().Any(s => s.ServiceName.Equals("vmcompute", StringComparison.OrdinalIgnoreCase));
        }

        // --- Ubuntu ---

        void Importer()
        {
            var disque = new DriveInfo(Path.GetPathRoot(Dossier));
            if (disque.AvailableFreeSpace < 6L << 30)
                throw new Echec("Il faut 6 Go libres sur le disque " + disque.Name.TrimEnd('\\') + " pour installer Ubuntu.");
            string image = Path.Combine(Dossier, "ubuntu.wsl");
            string erreurs = "";
            int code;
            try
            {
                using (var fichier = new FileStream(image, FileMode.Create, FileAccess.ReadWrite, FileShare.Read))
                {
                    Image.Telecharger(fichier, etape);
                    fichier.Flush(true);
                }
                // Gardé ouvert, le fichier vérifié ne peut pas être remplacé pendant qu'il est lu.
                using (var verrou = new FileStream(image, FileMode.Open, FileAccess.Read, FileShare.Read))
                {
                    if (!Image.Verifier(verrou))
                        throw new Echec("L'image d'Ubuntu a été modifiée. Rien n'a été installé.");
                    etape("Création d'Ubuntu…", -1);
                    // Sinon, WSL ouvre sa page de bienvenue par-dessus tout. Il note lui-même ici qu'elle a été vue.
                    using (var wsl = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Lxss"))
                        wsl.SetValue("OOBEComplete", 1, RegistryValueKind.DWord);
                    code = Wsl(ligne => erreurs += ligne + "\n", "--import", Nom, Path.Combine(Dossier, "Ubuntu"), image, "--version", "2");
                }
            }
            finally
            {
                File.Delete(image);
            }
            if (code == 0)
                return;
            if (Regex.IsMatch(erreurs, "HYPERV_NOT_INSTALLED|0x80370102|0x80370114"))
                throw new Echec("La virtualisation est désactivée sur ce PC. Active-la dans le BIOS (« Intel VT-x », « AMD-V » ou " +
                                "« SVM »), puis réessaie.");
            throw new Echec("Windows n'a pas pu créer Ubuntu. Redémarre le PC, puis réessaie. Les détails sont dans " + Journal.Chemin + ".");
        }

        /// <summary>Copie un fichier de ce programme dans Ubuntu, et vérifie qu'il est arrivé entier.</summary>
        void Copier(string nom)
        {
            etape("Copie du bureau dans Ubuntu…", -1);
            byte[] contenu = Ressource(nom);
            string empreinte;
            using (var sha = SHA256.Create())
                empreinte = BitConverter.ToString(sha.ComputeHash(contenu)).Replace("-", "").ToLowerInvariant();
            bool entier = false;
            Wsl(contenu, ligne => entier |= ligne.StartsWith(empreinte), "-d", Nom, "-u", "root", "--exec", "sh", "-c",
                "mkdir -p /root/bureau && cat > /root/bureau/" + nom + " && sha256sum /root/bureau/" + nom);
            if (!entier)
                throw new Echec("Ubuntu ne démarre pas. Redémarre le PC, puis réessaie. Les détails sont dans " + Journal.Chemin + ".");
        }

        static readonly Regex Avancement = new Regex(@"^(dl|pm)status:[^:]*:([\d.]+):");

        void Preparer()
        {
            string titre = "", echec = null;
            int code = Wsl(ligne =>
            {
                Match m = Avancement.Match(ligne);
                if (m.Success)   // la première moitié pour le téléchargement, la seconde pour l'installation
                    etape(titre, (int)(double.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture) / 2) + (m.Groups[1].Value == "pm" ? 50 : 0));
                else if (ligne.StartsWith("ETAPE "))
                    etape(titre = ligne.Substring(6), -1);
                else if (ligne.StartsWith("ECHEC "))
                    echec = ligne.Substring(6);
            }, "-d", Nom, "-u", "root", "--cd", "/", "--exec", "bash", "/root/bureau/installer.sh", Environment.UserName,
               CultureInfo.CurrentUICulture.Name, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
            if (code != 0)
                throw new Echec(echec ?? "La préparation d'Ubuntu s'est arrêtée. Les détails sont dans " + Journal.Chemin + ".");
        }

        // --- Raccourcis ---

        static IEnumerable<string> Raccourcis()
        {
            return new[] { Environment.SpecialFolder.Programs, Environment.SpecialFolder.DesktopDirectory }
                .Select(d => Path.Combine(Environment.GetFolderPath(d), Raccourci));
        }

        static void PoserRaccourcis()
        {
            string icone = Path.Combine(Dossier, "ubuntu-niri.ico");
            File.WriteAllBytes(icone, Ressource("icone.ico"));
            object shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            foreach (string chemin in Raccourcis())
            {
                object lien = shell.GetType().InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { chemin });
                Action<string, string> mettre = (propriete, valeur) =>
                    lien.GetType().InvokeMember(propriete, BindingFlags.SetProperty, null, lien, new object[] { valeur });
                mettre("TargetPath", Chemin("wslg.exe"));
                mettre("Arguments", "-d " + Nom + " --cd ~ -- ubuntu-niri");
                mettre("IconLocation", icone);
                mettre("Description", "Ubuntu avec le bureau niri et son Dock en verre");
                lien.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, lien, null);
            }
        }

        static byte[] Ressource(string nom)
        {
            using (var flux = Assembly.GetExecutingAssembly().GetManifestResourceStream(nom))
            using (var copie = new MemoryStream())
            {
                flux.CopyTo(copie);
                return copie.ToArray();
            }
        }
    }
}
