using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: AssemblyTitle("Installateur de Taskbar refont")]
[assembly: AssemblyProduct("Taskbar refont")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace TaskbarRefont
{
    static class Programme
    {
        /// <summary>
        /// Sans option, ouvre la fenêtre. « --silencieux » installe sans fenêtre, et
        /// « --silencieux --retirer » retire. « --ubuntu » en plus : pareil, pour Ubuntu au lieu du Dock.
        /// Renvoie 0 si tout va bien, 3 s'il faut redémarrer puis recommencer ; sinon, voir le journal.
        /// </summary>
        [STAThread]
        static int Main(string[] options)
        {
            bool seul;
            using (new Mutex(true, @"Global\Taskbar-refont", out seul))
            {
                if (!seul)
                    return 2;
                ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                if (options.Contains("--silencieux"))
                    return Silencieux(options.Contains("--ubuntu"), options.Contains("--retirer"));
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Fenetre());
                return 0;
            }
        }

        static int Silencieux(bool ubuntu, bool retirer)
        {
            string derniere = null;
            Action<string, int> noter = (texte, avancement) =>
            {
                if (texte != derniere)
                    Journal.Noter(derniere = texte);
            };
            var installation = new Installation(noter, question => false);
            try
            {
                if (ubuntu && retirer)
                    new Ubuntu(noter).Retirer();
                else if (ubuntu)
                {
                    if (!new Ubuntu(noter).Installer())
                    {
                        Journal.Noter("Redémarrage nécessaire.");
                        return 3;
                    }
                }
                else if (retirer)
                    installation.Retirer();
                else if (!installation.Installer())
                    throw new Echec("Le mod est installé, mais la barre n'a pas encore changé.");
                Journal.Noter("Terminé.");
                return 0;
            }
            catch (Exception e)
            {
                Journal.Noter(e.ToString());
                return 1;
            }
        }
    }

    class Fenetre : Form
    {
        const string Presentation =
            "Ta barre des tâches devient un Dock en Liquid Glass, avec le logo Windows, la flèche et les " +
            "icônes de droite. Windhawk et le mod MacOS Style Dock sont téléchargés depuis leurs sites officiels.";

        static readonly Color Accent = Color.FromArgb(0, 95, 184);
        readonly Label titre = new Label(), texte = new Label();
        readonly ProgressBar avancement = new ProgressBar();
        readonly Button principal = new Button(), secondaire = new Button(), troisieme = new Button();
        readonly Apercu image = new Apercu { Bounds = new Rectangle(0, 0, 560, 231) };
        bool enCours;

        public Fenetre()
        {
            SuspendLayout();
            AutoScaleDimensions = new SizeF(96, 96);
            AutoScaleMode = AutoScaleMode.Dpi;
            ClientSize = new Size(560, 430);
            Text = "Taskbar refont";
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            Font = new Font("Segoe UI", 10);
            BackColor = Color.White;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;

            titre.Font = new Font("Segoe UI Semibold", 15);
            titre.SetBounds(24, 246, 512, 34);
            texte.ForeColor = Color.FromArgb(70, 70, 70);
            texte.SetBounds(26, 284, 508, 78);
            avancement.SetBounds(28, 384, 504, 6);
            avancement.MarqueeAnimationSpeed = 30;
            Bouton(principal, 366, true);
            Bouton(secondaire, 194, false);
            Bouton(troisieme, 28, false);
            Controls.AddRange(new Control[] { image, titre, texte, avancement, principal, secondaire, troisieme });
            AcceptButton = principal;
            FormClosing += (s, e) => e.Cancel = enCours;
            Accueil();
            ResumeLayout(false);
        }

        static void Bouton(Button bouton, int x, bool plein)
        {
            bouton.SetBounds(x, 372, plein ? 166 : 160, 40);
            bouton.FlatStyle = FlatStyle.Flat;
            bouton.FlatAppearance.BorderColor = plein ? Accent : Color.FromArgb(200, 200, 200);
            bouton.BackColor = plein ? Accent : Color.White;
            bouton.ForeColor = plein ? Color.White : Color.FromArgb(30, 30, 30);
        }

        void Accueil()
        {
            image.Montrer("apercu.jpg");
            var ubuntu = new Choix("Ubuntu avec niri…", AccueilUbuntu);
            if (Installation.DejaFaite())
                Afficher("Le Dock est installé", "Tu peux remettre les réglages d'origine du Dock, ou retrouver ta barre " +
                         "des tâches d'avant.", new Choix("Réinstaller", Installer), new Choix("Retirer", Retirer), ubuntu);
            else
                Afficher("Ta barre des tâches, façon Dock", Presentation, new Choix("Installer", Installer), null, ubuntu);
        }

        void AccueilUbuntu()
        {
            image.Montrer("ubuntu.jpg");
            if (Ubuntu.Installe())
                Afficher("Ubuntu avec niri est installé", "Ouvre-le ici, ou avec « Ubuntu niri » dans le menu Démarrer. " +
                         "« Mettre à jour » garde tes fichiers.", new Choix("Ouvrir", OuvrirUbuntu),
                         new Choix("Mettre à jour", InstallerUbuntu), new Choix("Retirer", RetirerUbuntu));
            else
                Afficher("Ubuntu avec niri, dans Windows", "Un vrai Ubuntu 26.04 en plein écran, avec le bureau niri et le même " +
                         "Dock en verre. Il s'installe à côté de Windows, sans toucher à tes fichiers. Compte environ 700 Mo à " +
                         "télécharger et 6 Go de place.", new Choix("Installer", InstallerUbuntu), null, new Choix("Retour", Accueil));
        }

        class Choix
        {
            public readonly string Texte;
            public readonly Action Action;

            public Choix(string texte, Action action)
            {
                Texte = texte;
                Action = action;
            }
        }

        readonly Dictionary<Button, EventHandler> clics = new Dictionary<Button, EventHandler>();

        void Afficher(string nouveauTitre, string nouveauTexte, Choix choix, Choix autre = null, Choix dernier = null)
        {
            titre.Text = nouveauTitre;
            texte.Text = nouveauTexte;
            avancement.Visible = false;
            Relier(principal, choix);
            Relier(secondaire, autre);
            Relier(troisieme, dernier);
            principal.Focus();
        }

        void Relier(Button bouton, Choix choix)
        {
            EventHandler ancien;
            if (clics.TryGetValue(bouton, out ancien))
                bouton.Click -= ancien;
            bouton.Visible = choix != null;
            if (choix == null)
                return;
            bouton.Text = choix.Texte;
            bouton.Click += clics[bouton] = (s, e) => choix.Action();
        }

        Choix Fermer { get { return new Choix("Fermer", Close); } }

        bool Confirmer(string question)
        {
            return (bool)Invoke((Func<bool>)(() => MessageBox.Show(this, question, Text, MessageBoxButtons.YesNo,
                MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) == DialogResult.Yes));
        }

        void Installer()
        {
            Lancer("Installation en cours", etape => new Installation(etape, Confirmer).Installer(), fini =>
            {
                if (fini)
                    Afficher("C'est prêt", "Ta barre des tâches est transformée. Pour retrouver celle d'avant, relance ce " +
                             "programme et choisis « Retirer ».", Fermer);
                else
                    Afficher("Presque prêt", "Tout est installé, mais la barre n'a pas encore changé. Redémarre le PC " +
                             "pour finir.", Fermer);
            });
        }

        void Retirer()
        {
            Lancer("Retrait en cours", etape => { new Installation(etape, Confirmer).Retirer(); return true; }, fini =>
                Afficher("C'est retiré", "Ta barre des tâches d'origine est revenue.", Fermer));
        }

        void InstallerUbuntu()
        {
            Lancer("Installation d'Ubuntu", etape => new Ubuntu(etape).Installer(), fini =>
            {
                if (fini)
                    Afficher("Ubuntu est prêt", "Ouvre-le ici, ou plus tard avec « Ubuntu niri » sur le bureau ou dans le menu " +
                             "Démarrer. La touche Alt remplace la touche Windows dans niri : Alt + O montre toutes les fenêtres.",
                             new Choix("Ouvrir", OuvrirUbuntu), Fermer);
                else
                    Afficher("Redémarre ton PC", "Windows vient d'activer ce qu'il faut pour Linux. Redémarre le PC, relance ce " +
                             "programme et choisis encore « Ubuntu avec niri… » pour finir.", Fermer);
            });
        }

        void OuvrirUbuntu()
        {
            Lancer("Ouverture d'Ubuntu", etape => { new Ubuntu(etape).Ouvrir(); return true; }, fini => Close());
        }

        void RetirerUbuntu()
        {
            if (Confirmer("Tout ce que tu as enregistré dans cet Ubuntu sera effacé pour de bon.\n\nTes fichiers Windows ne " +
                          "sont pas touchés.\n\nSupprimer Ubuntu ?"))
                Lancer("Retrait en cours", etape => { new Ubuntu(etape).Retirer(); return true; }, fini =>
                    Afficher("C'est retiré", "Ubuntu et ses raccourcis sont supprimés.", Fermer));
        }

        async void Lancer(string nouveauTitre, Func<Action<string, int>, bool> travail, Action<bool> ensuite)
        {
            enCours = true;
            titre.Text = nouveauTitre;
            texte.Text = "";
            principal.Visible = secondaire.Visible = troisieme.Visible = false;
            avancement.Visible = true;
            try
            {
                bool resultat = await Task.Run(() => travail(
                    (etape, pourcent) => Invoke((Action)(() => Avancer(etape, pourcent)))));
                enCours = false;
                ensuite(resultat);
            }
            catch (Exception e)
            {
                enCours = false;
                Journal.Noter(e.ToString());
                Afficher("Ça n'a pas marché", e is Echec ? e.Message
                         : "Une erreur inattendue s'est produite. Les détails sont dans " + Journal.Chemin + ".", Fermer);
            }
        }

        void Avancer(string etape, int pourcent)
        {
            if (texte.Text != etape)
                texte.Text = etape;
            avancement.Style = pourcent < 0 ? ProgressBarStyle.Marquee : ProgressBarStyle.Continuous;
            if (pourcent >= 0)
                avancement.Value = Math.Min(pourcent, 100);
        }
    }

    /// <summary>L'image du Dock en haut de la fenêtre.</summary>
    class Apercu : Control
    {
        Image image;

        public Apercu()
        {
            DoubleBuffered = true;
        }

        public void Montrer(string nom)
        {
            image = Image.FromStream(Assembly.GetExecutingAssembly().GetManifestResourceStream(nom));
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
            e.Graphics.DrawImage(image, ClientRectangle);
        }
    }
}
