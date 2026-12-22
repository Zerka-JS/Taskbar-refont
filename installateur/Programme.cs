using System;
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
        /// « --silencieux --retirer » retire. Renvoie 0 si tout va bien ; sinon, voir le journal.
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
                    return Silencieux(options.Contains("--retirer"));
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new Fenetre());
                return 0;
            }
        }

        static int Silencieux(bool retirer)
        {
            string derniere = null;
            var installation = new Installation((texte, avancement) =>
            {
                if (texte != derniere)
                    Journal.Noter(derniere = texte);
            }, question => false);
            try
            {
                if (retirer)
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
        readonly Button principal = new Button(), secondaire = new Button();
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

            var image = new Apercu { Bounds = new Rectangle(0, 0, 560, 231) };
            titre.Font = new Font("Segoe UI Semibold", 15);
            titre.SetBounds(24, 246, 512, 34);
            texte.ForeColor = Color.FromArgb(70, 70, 70);
            texte.SetBounds(26, 284, 508, 78);
            avancement.SetBounds(28, 384, 504, 6);
            avancement.MarqueeAnimationSpeed = 30;
            Bouton(principal, 366, true);
            Bouton(secondaire, 192, false);
            Controls.AddRange(new Control[] { image, titre, texte, avancement, principal, secondaire });
            AcceptButton = principal;
            FormClosing += (s, e) => e.Cancel = enCours;
            Accueil();
            ResumeLayout(false);
        }

        static void Bouton(Button bouton, int x, bool plein)
        {
            bouton.SetBounds(x, 372, 166, 40);
            bouton.FlatStyle = FlatStyle.Flat;
            bouton.FlatAppearance.BorderColor = plein ? Accent : Color.FromArgb(200, 200, 200);
            bouton.BackColor = plein ? Accent : Color.White;
            bouton.ForeColor = plein ? Color.White : Color.FromArgb(30, 30, 30);
        }

        void Accueil()
        {
            if (Installation.DejaFaite())
                Afficher("Le Dock est installé", "Tu peux remettre les réglages d'origine du Dock, ou retrouver ta barre " +
                         "des tâches d'avant.", "Réinstaller", Installer, "Retirer", Retirer);
            else
                Afficher("Ta barre des tâches, façon Dock", Presentation, "Installer", Installer, null, null);
        }

        EventHandler clicPrincipal, clicSecondaire;

        void Afficher(string nouveauTitre, string nouveauTexte, string bouton, Action action,
                      string autreBouton, Action autreAction)
        {
            titre.Text = nouveauTitre;
            texte.Text = nouveauTexte;
            avancement.Visible = false;
            principal.Click -= clicPrincipal;
            secondaire.Click -= clicSecondaire;
            principal.Text = bouton;
            principal.Click += clicPrincipal = (s, e) => action();
            principal.Visible = true;
            secondaire.Visible = autreBouton != null;
            if (autreBouton != null)
            {
                secondaire.Text = autreBouton;
                secondaire.Click += clicSecondaire = (s, e) => autreAction();
            }
            principal.Focus();
        }

        void Installer()
        {
            Lancer("Installation en cours", i => i.Installer(), fini =>
            {
                if (fini)
                    Afficher("C'est prêt", "Ta barre des tâches est transformée. Pour retrouver celle d'avant, relance ce " +
                             "programme et choisis « Retirer ».", "Fermer", Close, null, null);
                else
                    Afficher("Presque prêt", "Tout est installé, mais la barre n'a pas encore changé. Redémarre le PC " +
                             "pour finir.", "Fermer", Close, null, null);
            });
        }

        void Retirer()
        {
            Lancer("Retrait en cours", i => { i.Retirer(); return true; }, fini =>
                Afficher("C'est retiré", "Ta barre des tâches d'origine est revenue.", "Fermer", Close, null, null));
        }

        async void Lancer(string nouveauTitre, Func<Installation, bool> travail, Action<bool> ensuite)
        {
            enCours = true;
            titre.Text = nouveauTitre;
            texte.Text = "";
            principal.Visible = secondaire.Visible = false;
            avancement.Visible = true;
            var installation = new Installation(
                (etape, pourcent) => Invoke((Action)(() => Avancer(etape, pourcent))),
                question => (bool)Invoke((Func<bool>)(() => MessageBox.Show(this, question, Text,
                    MessageBoxButtons.YesNo, MessageBoxIcon.Warning) == DialogResult.Yes)));
            try
            {
                bool resultat = await Task.Run(() => travail(installation));
                enCours = false;
                ensuite(resultat);
            }
            catch (Exception e)
            {
                enCours = false;
                Journal.Noter(e.ToString());
                Afficher("Ça n'a pas marché", e is Echec ? e.Message
                         : "Une erreur inattendue s'est produite. Les détails sont dans " + Journal.Chemin + ".",
                         "Fermer", Close, null, null);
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
        readonly Image image = Image.FromStream(
            Assembly.GetExecutingAssembly().GetManifestResourceStream("apercu.jpg"));

        public Apercu()
        {
            DoubleBuffered = true;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
            e.Graphics.DrawImage(image, ClientRectangle);
        }
    }
}
