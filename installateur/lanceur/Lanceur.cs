using System;
using System.Diagnostics;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Ubuntu niri")]

namespace TaskbarRefont
{
    /// <summary>Ce que lance le raccourci « Ubuntu niri » : ouvre le bureau, ou y revient s'il est déjà ouvert.</summary>
    static class Lanceur
    {
        [STAThread]
        static void Main()
        {
            if (FenetreUbuntu.Activer())
                return;
            try
            {
                Process.Start(FenetreUbuntu.Wsl("wslg.exe"), "-d " + FenetreUbuntu.Distribution + " --cd ~ -- ubuntu-niri");
                if (FenetreUbuntu.Attendre())
                    return;
            }
            catch (System.ComponentModel.Win32Exception) { }   // WSL a été désinstallé
            MessageBox.Show("Ubuntu ne s'est pas ouvert. Redémarre le PC, puis réessaie. Si ça continue, relance l'installateur " +
                "et choisis « Mettre à jour » : tes fichiers sont gardés.", "Ubuntu niri", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }
}
