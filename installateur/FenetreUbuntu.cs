using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace TaskbarRefont
{
    /// <summary>La fenêtre d'Ubuntu, vue depuis Windows. Sert à l'installateur et au lanceur.</summary>
    static class FenetreUbuntu
    {
        public const string Distribution = "Ubuntu-niri";

        /// <summary>Le chemin d'un programme de WSL : celui du paquet récent, sinon celui de Windows.</summary>
        public static string Wsl(string programme)
        {
            string recent = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "WSL", programme);
            return File.Exists(recent) ? recent : Path.Combine(Environment.SystemDirectory, programme);
        }

        /// <summary>Attend la fenêtre et la met devant : Windows ne lui donne pas le clavier de lui-même.</summary>
        public static bool Attendre()
        {
            for (int i = 0; i < 240; i++)
            {
                Thread.Sleep(250);
                if (Trouver() == IntPtr.Zero)
                    continue;
                Thread.Sleep(1000);   // le temps qu'elle prenne sa taille
                return Activer();
            }
            return false;
        }

        /// <summary>Met la fenêtre devant si elle est déjà ouverte.</summary>
        public static bool Activer()
        {
            IntPtr fenetre = Trouver();
            if (fenetre == IntPtr.Zero)
                return false;
            if (IsIconic(fenetre))
                ShowWindow(fenetre, 9 /* SW_RESTORE */);
            SetForegroundWindow(fenetre);
            return true;
        }

        static IntPtr Trouver()
        {
            IntPtr trouvee = IntPtr.Zero;
            EnumWindows((fenetre, rien) =>
            {
                var classe = new StringBuilder(64);
                var titre = new StringBuilder(128);
                GetClassName(fenetre, classe, classe.Capacity);
                GetWindowText(fenetre, titre, titre.Capacity);
                // WSLg montre les fenêtres de Linux dans des « RAIL_WINDOW », et ajoute le nom de la distribution au titre.
                if (IsWindowVisible(fenetre) && classe.ToString() == "RAIL_WINDOW" && titre.ToString().StartsWith("Ubuntu niri"))
                    trouvee = fenetre;
                return trouvee == IntPtr.Zero;
            }, IntPtr.Zero);
            return trouvee;
        }

        delegate bool VoirFenetre(IntPtr fenetre, IntPtr rien);
        [DllImport("user32.dll")] static extern bool EnumWindows(VoirFenetre voir, IntPtr rien);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr fenetre);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr fenetre);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr fenetre, int commande);
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr fenetre);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr fenetre, StringBuilder texte, int taille);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr fenetre, StringBuilder texte, int taille);
    }
}
