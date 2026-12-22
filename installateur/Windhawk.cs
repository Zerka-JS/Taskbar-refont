using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using System.Text;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace TaskbarRefont
{
    /// <summary>
    /// Le Windhawk installé sur ce PC. Un mod y est installé comme le fait Windhawk 1.7.3 :
    /// mêmes fichiers, mêmes valeurs dans le registre.
    /// </summary>
    class Windhawk
    {
        public const string Mod = "macos-style-dock";
        const string Service = "Windhawk";

        // Ces mods modifient aussi la barre des tâches : MacOS Style Dock demande de les désactiver.
        static readonly string[] Incompatibles =
        {
            "local@" + Mod, "taskbar-icon-size", "taskbar-dock-animation",
            "taskbar-dock-animation-plus", "mac-island-dock", "taskbar-multirow",
            "taskbar-start-button-position", "taskbar-thumbnails"
        };

        public Version Version { get; private set; }
        string dossier, donnees, compilateur, cle;

        /// <summary>Renvoie null si Windhawk n'est pas installé.</summary>
        public static Windhawk Trouver()
        {
            string commande;
            using (var service = Machine().OpenSubKey(@"SYSTEM\CurrentControlSet\Services\" + Service))
                commande = service == null ? null : service.GetValue("ImagePath") as string;
            if (commande == null)
                return null;
            string exe = commande.StartsWith("\"")
                ? commande.Split('"')[1]
                : commande.Substring(0, commande.IndexOf(".exe", StringComparison.OrdinalIgnoreCase) + 4);
            if (!File.Exists(exe))
                return null;

            var infos = FileVersionInfo.GetVersionInfo(exe);
            var w = new Windhawk
            {
                dossier = Path.GetDirectoryName(exe),
                Version = new Version(infos.FileMajorPart, infos.FileMinorPart, infos.FileBuildPart)
            };
            w.donnees = w.Chemin("AppDataPath");
            w.compilateur = w.Chemin("CompilerPath");
            string[] registre = w.Ini("RegistryKey").Split(new[] { '\\' }, 2);
            if (registre.Length != 2 || (registre[0] != "HKLM" && registre[0] != "HKEY_LOCAL_MACHINE"))
                throw new Echec("Windhawk est installé d'une façon inhabituelle. Installe les réglages à la main, comme indiqué dans le guide.");
            w.cle = registre[1];
            return w;
        }

        public static RegistryKey Machine()
        {
            return RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64);
        }

        string Ini(string nom)
        {
            var valeur = new StringBuilder(1024);
            GetPrivateProfileString("Storage", nom, "", valeur, valeur.Capacity, Path.Combine(dossier, "windhawk.ini"));
            return valeur.ToString();
        }

        string Chemin(string nom)
        {
            return Path.GetFullPath(Path.Combine(dossier, Environment.ExpandEnvironmentVariables(Ini(nom))));
        }

        string CleMods { get { return cle + @"\Engine\Mods"; } }
        string CleMod { get { return CleMods + "\\" + Mod; } }
        string DossierDll { get { return Path.Combine(donnees, @"Engine\Mods\64"); } }
        string Source { get { return Path.Combine(donnees, "ModsSource", Mod + ".wh.cpp"); } }
        string Profil { get { return Path.Combine(donnees, "userprofile.json"); } }

        object Lire(string nom)
        {
            using (var k = Machine().OpenSubKey(CleMod))
                return k == null ? null : k.GetValue(nom);
        }

        // --- État du mod ---

        /// <summary>Version du mod installé et utilisable, ou null.</summary>
        public Version VersionMod()
        {
            string dll = Lire("LibraryFileName") as string;
            Version version;
            if (dll == null || !File.Exists(Path.Combine(DossierDll, dll)))
                return null;
            return Version.TryParse(Lire("Version") as string, out version) ? version : null;
        }

        public bool ModActif()
        {
            return Lire("LibraryFileName") != null && !1.Equals(Lire("Disabled"));
        }

        public Dictionary<string, object> Reglages()
        {
            using (var k = Machine().OpenSubKey(CleMod + @"\Settings"))
                return k == null ? null : k.GetValueNames().ToDictionary(n => n, n => k.GetValue(n));
        }

        public string[] ModsActifs()
        {
            using (var mods = Machine().OpenSubKey(CleMods))
            {
                if (mods == null)
                    return new string[0];
                return mods.GetSubKeyNames().Where(nom =>
                {
                    using (var k = mods.OpenSubKey(nom))
                        return k.GetValue("LibraryFileName") != null && !1.Equals(k.GetValue("Disabled"));
                }).ToArray();
            }
        }

        public string[] ModsIncompatibles()
        {
            return ModsActifs().Intersect(Incompatibles).ToArray();
        }

        public bool AutresMods()
        {
            using (var mods = Machine().OpenSubKey(CleMods))
                return mods != null && mods.GetSubKeyNames().Any(nom => nom != Mod);
        }

        /// <summary>
        /// Ce que Windhawk dit du mod dans l'Explorateur de cette session : « Loaded », une tâche en
        /// cours comme « Loading symbols... », ou null s'il n'y est pas.
        /// </summary>
        public string Etat(string categorie)
        {
            string etats = Path.Combine(donnees, @"Engine\ModsWritable", categorie);
            if (!Directory.Exists(etats))
                return null;
            int session = Process.GetCurrentProcess().SessionId;
            foreach (string fichier in Directory.GetFiles(etats, "*_" + Mod))
            {
                try
                {
                    // Nom : <gestionnaire>_<date>_<processus>_<mod>. Contenu : explorer.exe|<état>.
                    int pid = int.Parse(Path.GetFileName(fichier).Split('_')[2]);
                    if (Process.GetProcessById(pid).SessionId != session)
                        continue;
                    using (var flux = new FileStream(fichier, FileMode.Open, FileAccess.Read,
                                                     FileShare.ReadWrite | FileShare.Delete))
                    using (var lecteur = new StreamReader(flux, Encoding.Unicode))
                    {
                        string[] contenu = lecteur.ReadToEnd().Split(new[] { '|' }, 2);
                        if (contenu.Length == 2 && contenu[0].Equals("explorer.exe", StringComparison.OrdinalIgnoreCase))
                            return contenu[1];
                    }
                }
                catch (IOException) { }        // le mod vient de se décharger
                catch (ArgumentException) { }  // l'Explorateur vient de se fermer
            }
            return null;
        }

        // --- Modifications ---

        public void InstallerMod(string version, byte[] dll, byte[] source)
        {
            Directory.CreateDirectory(DossierDll);
            CopierBibliotheques();

            string nom;
            var hasard = new Random();
            do nom = Mod + "_" + version + "_" + hasard.Next(100000, 1000000) + ".dll";
            while (File.Exists(Path.Combine(DossierDll, nom)));
            File.WriteAllBytes(Path.Combine(DossierDll, nom), dll);
            Directory.CreateDirectory(Path.GetDirectoryName(Source));
            File.WriteAllBytes(Source, source);

            using (var k = Machine().CreateSubKey(CleMod))
            {
                // Désactivé jusqu'à l'écriture des réglages, pour ne pas démarrer avec des zéros.
                if (k.GetValue("LibraryFileName") == null)
                    k.SetValue("Disabled", 1, RegistryValueKind.DWord);
                k.SetValue("Include", "explorer.exe|StartMenuExperienceHost.exe|ShellExperienceHost.exe|ShellHost.exe|SearchHost.exe");
                k.SetValue("Exclude", "");
                k.SetValue("Architecture", "x86-64");
                k.SetValue("Version", version);
                k.SetValue("LibraryFileName", nom);
            }
            NettoyerDll(nom);
            NoterVersion(version);
        }

        /// <summary>Copie à côté des mods les bibliothèques dont ils ont besoin.</summary>
        void CopierBibliotheques()
        {
            string depuis = Path.Combine(compilateur, @"x86_64-w64-mingw32\bin");
            foreach (var paire in new Dictionary<string, string>
            {
                { "libc++.dll", "libc++.whl" },
                { "libunwind.dll", "libunwind.whl" },
                { "windhawk-mod-shim.dll", "windhawk-mod-shim.dll" }
            })
            {
                string source = Path.Combine(depuis, paire.Key), copie = Path.Combine(DossierDll, paire.Value);
                // Une copie déjà là a été faite par Windhawk, qui la tient à jour lui-même.
                if (!File.Exists(copie))
                    File.Copy(source, copie);
            }
        }

        public void EcrireReglages(Dictionary<string, object> reglages, bool remplacer)
        {
            using (var k = Machine().CreateSubKey(CleMod + @"\Settings"))
            {
                if (remplacer)
                    foreach (string nom in k.GetValueNames())
                        k.DeleteValue(nom);
                foreach (var r in reglages)
                    if (r.Value is int)
                        k.SetValue(r.Key, r.Value, RegistryValueKind.DWord);
                    else
                        k.SetValue(r.Key, (string)r.Value, RegistryValueKind.String);
            }
            using (var k = Machine().CreateSubKey(CleMod))
            {
                // Le mod relit ses réglages quand cette valeur change.
                int avant = k.GetValue("SettingsChangeTime") as int? ?? 0;
                int maintenant = (int)(DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds;
                k.SetValue("SettingsChangeTime", Math.Max(maintenant, avant + 1), RegistryValueKind.DWord);
            }
        }

        public void ActiverMod(bool actif)
        {
            using (var k = Machine().CreateSubKey(CleMod))
                k.SetValue("Disabled", actif ? 0 : 1, RegistryValueKind.DWord);
        }

        /// <summary>Efface le mod. Il doit déjà être désactivé et déchargé.</summary>
        public void EffacerMod()
        {
            Machine().DeleteSubKeyTree(CleMod, false);
            Machine().DeleteSubKeyTree(cle + @"\Engine\ModsWritable\" + Mod, false);
            NettoyerDll(null);
            File.Delete(Source);
            string stockage = Path.Combine(donnees, @"Engine\ModsWritable\mod-storage", Mod);
            if (Directory.Exists(stockage))
                Directory.Delete(stockage, true);
            NoterVersion(null);
        }

        void NettoyerDll(string garder)
        {
            foreach (string dll in Directory.GetFiles(DossierDll, Mod + "_*.dll"))
            {
                if (Path.GetFileName(dll) == garder)
                    continue;
                try { File.Delete(dll); }
                catch (IOException) { }                  // encore utilisée : Windhawk l'effacera
                catch (UnauthorizedAccessException) { }
            }
        }

        /// <summary>Permet à Windhawk de proposer les mises à jour du mod.</summary>
        void NoterVersion(string version)
        {
            var json = new JavaScriptSerializer();
            Dictionary<string, object> profil = null;
            if (File.Exists(Profil))
            {
                try { profil = json.Deserialize<Dictionary<string, object>>(File.ReadAllText(Profil)); }
                catch (ArgumentException) { return; }    // illisible : on n'y touche pas
            }
            profil = profil ?? new Dictionary<string, object>();
            object valeur;
            var mods = profil.TryGetValue("mods", out valeur) ? valeur as Dictionary<string, object> : null;
            mods = mods ?? new Dictionary<string, object>();
            if (version == null)
                mods.Remove(Mod);
            else
                mods[Mod] = new Dictionary<string, object> { { "version", version } };
            profil["mods"] = mods;
            File.WriteAllText(Profil, json.Serialize(profil));
        }

        public void Demarrer()
        {
            using (var service = new ServiceController(Service))
            {
                if (service.Status == ServiceControllerStatus.Stopped)
                    service.Start();
                service.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(30));
            }
        }

        public void Desinstaller()
        {
            // « _?= » : le désinstallateur travaille sur place, ce qui permet d'attendre sa fin.
            string exe = Path.Combine(dossier, "uninstall.exe");
            using (var p = Process.Start(new ProcessStartInfo(exe, "/S _?=" + dossier) { UseShellExecute = false }))
                if (!p.WaitForExit(120000) || p.ExitCode != 0)
                    throw new Echec("La barre d'origine est revenue, mais Windhawk n'a pas pu être désinstallé. Tu peux le faire depuis les paramètres de Windows.");
            File.Delete(exe);
            if (Directory.Exists(dossier) && !Directory.EnumerateFileSystemEntries(dossier).Any())
                Directory.Delete(dossier);
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        static extern int GetPrivateProfileString(string section, string cle, string defaut,
                                                  StringBuilder valeur, int taille, string fichier);
    }
}
