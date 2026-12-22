# Essaie l'installateur sur un vrai Windows : installe d'un clic, contrôle, puis retire.
# À lancer sur une machine jetable (celle du workflow) : Windhawk, puis Ubuntu, y sont installés et retirés.
param(
    [Parameter(Mandatory)] [string] $Exe,
    [Parameter(Mandatory)] [string] $Captures,
    [Parameter(Mandatory)] [ValidateSet('en-un-clic', 'cas-particuliers', 'retraits', 'ubuntu')] [string] $Scenario,
    [switch] $CapturesDansLeJournal
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing, System.Windows.Forms, UIAutomationClient, UIAutomationTypes
Add-Type -Namespace Essai -Name Entrees -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte touche, byte scan, uint options, IntPtr info);
[DllImport("user32.dll")] public static extern void mouse_event(uint options, int x, int y, uint donnees, IntPtr info);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(
    IntPtr fenetre, uint message, IntPtr w, string l, uint options, uint delai, out IntPtr resultat);
[DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr fenetre, System.Text.StringBuilder texte, int taille);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr fenetre, System.Text.StringBuilder texte, int taille);
public static string FenetreActive() {
    var texte = new System.Text.StringBuilder(256);
    GetWindowText(GetForegroundWindow(), texte, texte.Capacity);
    var classe = new System.Text.StringBuilder(64);
    GetClassName(GetForegroundWindow(), classe, classe.Capacity);
    return texte + " [" + classe + "]";
}
[StructLayout(LayoutKind.Sequential)] struct BarreAppli {
    public int Taille; public IntPtr Fenetre; public uint Message, Bord; public int G, H, D, B; public IntPtr Etat;
}
[DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint message, ref BarreAppli barre);
[StructLayout(LayoutKind.Sequential)] struct Cadre { public int G, H, D, B; }
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string classe, string titre);
[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr fenetre, out Cadre cadre);
public static string EtatBarre() {
    var barre = new BarreAppli { Taille = Marshal.SizeOf(typeof(BarreAppli)) };
    Cadre c; GetWindowRect(FindWindow("Shell_TrayWnd", null), out c);
    return "masquage " + SHAppBarMessage(4 /* ABM_GETSTATE */, ref barre) + ", barre de y=" + c.H + " à " + c.B;
}
public static void MasquageAuto(bool actif) {
    var barre = new BarreAppli { Taille = Marshal.SizeOf(typeof(BarreAppli)), Etat = new IntPtr(actif ? 1 : 0) };
    SHAppBarMessage(10 /* ABM_SETSTATE */, ref barre);
}
'@

$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force $Captures | Out-Null
$journal = "$env:windir\Logs\Taskbar-refont.log"
$cleMod = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods\macos-style-dock'
$cleAvant = 'HKLM:\SOFTWARE\Taskbar-refont'
$avancee = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$themes = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$recherche = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
$attendus = Get-Content "$PSScriptRoot\..\reglages-windhawk.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$script:echecs = 0

function Verifier([string] $quoi, [bool] $ok) {
    if ($ok) { Write-Host "  OK     $quoi" }
    else { Write-Host "::error::$quoi"; $script:echecs++ }
}

function Capturer([string] $nom, [int] $bas = 0) {
    $ecran = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $haut = if ($bas) { $ecran.Height - $bas } else { 0 }
    $image = New-Object Drawing.Bitmap $ecran.Width, ($ecran.Height - $haut)
    $g = [Drawing.Graphics]::FromImage($image)
    $g.CopyFromScreen(0, $haut, 0, 0, $image.Size)
    $g.Dispose()
    $image.Save("$Captures\$nom.png")
    if ($CapturesDansLeJournal) {
        $flux = New-Object IO.MemoryStream
        $image.Save($flux, [Drawing.Imaging.ImageFormat]::Jpeg)
        Write-Host "::group::Capture $nom"
        Write-Host "CAPTURE $nom $([Convert]::ToBase64String($flux.ToArray()))"
        Write-Host '::endgroup::'
    }
    $image.Dispose()
}

function PixelsDifferents([string] $a, [string] $b) {
    $x = New-Object Drawing.Bitmap "$Captures\$a.png"; $y = New-Object Drawing.Bitmap "$Captures\$b.png"
    $n = 0
    for ($i = 0; $i -lt $x.Width; $i += 4) {
        for ($j = 0; $j -lt $x.Height; $j += 4) { if ($x.GetPixel($i, $j) -ne $y.GetPixel($i, $j)) { $n++ } }
    }
    $x.Dispose(); $y.Dispose()
    return $n
}

function Souris([int] $x, [int] $y) {
    $ecran = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    # En coordonnées absolues (0 à 65535), comme un vrai mouvement.
    [Essai.Entrees]::mouse_event(0x8001, [int](65535 * $x / $ecran.Width), [int](65535 * $y / $ecran.Height), 0, [IntPtr]::Zero)
}

function Theme([int] $clair) {
    Set-ItemProperty $themes SystemUsesLightTheme $clair -Type DWord
    $resultat = [IntPtr]::Zero
    [void][Essai.Entrees]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 3000, [ref] $resultat)
    Start-Sleep 3
}

function Lancer([string] $options) {
    $p = Start-Process $Exe $options -PassThru -Wait
    return $p.ExitCode
}

function Reglage([string] $cle, [string] $nom) {
    if (Test-Path $cle) { (Get-Item $cle).GetValue($nom) }
}

function BarreWindows {
    "$(Reglage $avancee TaskbarAl)|$(Reglage $avancee ShowTaskViewButton)|$(Reglage $recherche SearchboxTaskbarMode)"
}

function DllDansLExplorateur {
    @(Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.Modules } |
        Where-Object ModuleName -like 'macos-style-dock_*')
}

function ReglagesDifferents {
    $cle = Get-Item "$cleMod\Settings"
    @($attendus.PSObject.Properties | Where-Object { $cle.GetValue($_.Name) -cne $_.Value } | ForEach-Object Name)
}

function BarreVisible {
    # Masquée, elle ne réserve plus sa place en bas de l'écran.
    [Windows.Forms.SystemInformation]::WorkingArea.Bottom -le [Windows.Forms.Screen]::PrimaryScreen.Bounds.Height - 40
}

function FigerLeVerre {
    # Win+Ctrl+Maj+G : sinon, la barre est absente des captures.
    foreach ($options in 0, 2) {
        $touches = 0x5B, 0x11, 0x10, 0x47
        if ($options) { [array]::Reverse($touches) }
        foreach ($t in $touches) { [Essai.Entrees]::keybd_event($t, 0, $options, [IntPtr]::Zero) }
    }
    Start-Sleep 2
}

function RedemarrerLExplorateur {
    # Comme à l'ouverture d'une session. Rend la main dès que le mod y est chargé.
    $anciens = (Get-Process explorer).Id
    Stop-Process -Name explorer -Force
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep 1
        if (@(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object Id -notin $anciens) -and (DllDansLExplorateur)) { break }
        if ($i -eq 15 -and -not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer }
    }
    Verifier 'le mod se recharge avec l''Explorateur' ((DllDansLExplorateur).Count -ge 1)
}

function VerifierInstallation {
    $differents = ReglagesDifferents
    Verifier "les $(@($attendus.PSObject.Properties).Count) réglages sont en place $differents" ($differents.Count -eq 0)
    Verifier 'le mod est activé' ((Reglage $cleMod Disabled) -eq 0)
    Verifier 'le service Windhawk tourne' ((Get-Service Windhawk).Status -eq 'Running')
    Verifier 'le mod est chargé dans l''Explorateur' ((DllDansLExplorateur).Count -ge 1)
    Verifier 'la barre est centrée, sans Recherche ni Vue des tâches' ((BarreWindows) -eq '1|0|0')
}

# --- La fenêtre de l'installateur, pilotée comme le ferait une personne ---

function Textes {
    $racine = [Windows.Automation.AutomationElement]::RootElement.FindFirst('Children', $script:parPid)
    if ($racine) { @($racine.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition)) }
}

function Bouton([string] $nom) {
    Textes | Where-Object { $_.Current.Name -eq $nom -and $_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' } | Select-Object -First 1
}

function Cliquer([string] $nom) {
    $bouton = Bouton $nom
    if ($bouton) { $bouton.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
    else { Verifier "le bouton « $nom » existe" $false }
}

function OuvrirLaFenetre {
    $fenetre = Start-Process $Exe -PassThru
    $script:parPid = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $fenetre.Id
    for ($i = 0; $i -lt 60 -and -not (Bouton 'Installer'); $i++) { Start-Sleep -Milliseconds 500 }
    Start-Sleep 1
}

function CliquerEtAttendre([string] $nom, [int] $secondes) {
    # Clique, montre les étapes qui passent, et rend tout le texte affiché à la fin.
    $chrono = [Diagnostics.Stopwatch]::StartNew()
    Cliquer $nom
    $derniere = ''
    while ($chrono.Elapsed.TotalSeconds -lt $secondes -and -not (Bouton 'Fermer')) {
        $etape = (Textes | Where-Object { $_.Current.Name -like '*…' } | Select-Object -First 1).Current.Name
        if ($etape -and $etape -ne $derniere) { Write-Host "  $([int]$chrono.Elapsed.TotalSeconds) s  $etape"; $derniere = $etape }
        Start-Sleep -Milliseconds 250
    }
    $fin = @(Textes | ForEach-Object { $_.Current.Name }) -join ' / '
    Write-Host "  $([int]$chrono.Elapsed.TotalSeconds) s  $fin"
    $fin
}

function Terminer {
    Write-Host '== Journal'
    Get-Content $journal -Encoding UTF8 | ForEach-Object { Write-Host "  $_" }
    if ($script:echecs) { Write-Host "::error::$($script:echecs) contrôle(s) en échec"; exit 1 }
    Write-Host 'Tout est bon.'
    exit 0
}

Write-Host '== Machine'
Write-Host (Get-CimInstance Win32_OperatingSystem | ForEach-Object { "$($_.Caption) $($_.Version)" })
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
    Write-Host 'Explorateur absent : je le lance.'
    Start-Process explorer
    Start-Sleep 10
}
Get-Process explorer | ForEach-Object { Write-Host "Explorateur : processus $($_.Id), session $($_.SessionId) (ici : $((Get-Process -Id $PID).SessionId))" }
if ($Scenario -eq 'retraits') {
    function RetirerPendant([scriptblock] $incident) {
        # Provoque l'incident pendant la désinstallation de Windhawk.
        $lignes = @(Get-Content $journal).Count
        $p = Start-Process $Exe '--silencieux --retirer' -PassThru
        $null = $p.Handle   # sinon, ExitCode reste vide
        for ($i = 0; $i -lt 300 -and -not (Get-Content $journal -Encoding UTF8 | Select-Object -Skip $lignes | Select-String 'Désinstallation de Windhawk'); $i++) { Start-Sleep -Milliseconds 200 }
        Start-Sleep 1
        & $incident
        $p.WaitForExit()
        Verifier 'le retrait réussit' ($p.ExitCode -eq 0)
        Verifier 'la barre est là dès la fin' (BarreVisible)
        Write-Host "  $([Essai.Entrees]::EtatBarre())"
    }
    Write-Host '== L''Explorateur s''arrête pendant le retrait'
    Verifier 'préparation' ((Lancer '--silencieux') -eq 0)
    RetirerPendant { Stop-Process -Name explorer -Force }
    Write-Host '== La barre se masque pendant le retrait'
    Verifier 'préparation' ((Lancer '--silencieux') -eq 0)
    RetirerPendant { [Essai.Entrees]::MasquageAuto($true) }

    Write-Host '== Installer, rouvrir la session, réinstaller, puis retirer aussitôt, plusieurs fois'
    foreach ($tour in 1..3) {
        Verifier "tour $tour : installation" ((Lancer '--silencieux') -eq 0)
        RedemarrerLExplorateur
        Start-Sleep 10
        FigerLeVerre
        Verifier "tour $tour : réinstallation" ((Lancer '--silencieux') -eq 0)
        Verifier "tour $tour : le retrait réussit" ((Lancer '--silencieux --retirer') -eq 0)
        Verifier "tour $tour : la barre est là dès la fin" (BarreVisible)
    }
    Terminer
}
if ($Scenario -eq 'cas-particuliers') {
    Write-Host '== Retrait juste après l''ouverture de la session'
    Verifier 'préparation' ((Lancer '--silencieux') -eq 0)
    RedemarrerLExplorateur
    Verifier 'il réussit' ((Lancer '--silencieux --retirer') -eq 0)
    Verifier 'la barre d''origine est visible' (BarreVisible)
    Capturer '1-retire-tot' 240

    Write-Host '== Retrait alors que le masquage automatique est resté activé'
    # Le mod s'en sert, et peut le laisser ainsi si l'Explorateur s'arrête brusquement.
    Verifier 'préparation' ((Lancer '--silencieux') -eq 0)
    Set-ItemProperty $cleMod Disabled 1 -Type DWord
    Start-Sleep 5
    [Essai.Entrees]::MasquageAuto($true)
    Start-Sleep 2
    Verifier 'la barre est masquée avant' (-not (BarreVisible))
    Verifier 'il réussit' ((Lancer '--silencieux --retirer') -eq 0)
    Verifier 'la barre d''origine est visible' (BarreVisible)
    Capturer '2-retire-masquee' 240

    Write-Host '== Chez quelqu''un qui avait déjà Windhawk et le mod'
    Verifier 'préparation' ((Lancer '--silencieux') -eq 0)
    Remove-Item $cleAvant -Recurse
    Set-ItemProperty "$cleMod\Settings" 'dockSize.size' 48 -Type DWord
    Set-ItemProperty "$cleMod\Settings" 'perso' 'à garder'
    Verifier 'l''installation réussit' ((Lancer '--silencieux') -eq 0)
    VerifierInstallation
    Verifier 'le retrait réussit' ((Lancer '--silencieux --retirer') -eq 0)
    Verifier 'ses réglages sont revenus' ((Reglage "$cleMod\Settings" 'dockSize.size') -eq 48 -and (Reglage "$cleMod\Settings" 'perso') -ceq 'à garder')
    Verifier 'son mod est toujours actif' ((Reglage $cleMod Disabled) -eq 0 -and (DllDansLExplorateur).Count -ge 1)
    Terminer
}

if ($Scenario -eq 'ubuntu') {
    $env:WSL_UTF8 = '1'
    $raccourcis = 'Programs', 'Desktop' | ForEach-Object { Join-Path ([Environment]::GetFolderPath($_)) 'Ubuntu niri.lnk' }
    function Distributions { @(wsl.exe --list --quiet 2>$null | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    $avant = Distributions
    Write-Host "WSL : $((wsl.exe --version) -join ' | ')"
    Write-Host "Distributions avant : $avant"

    Write-Host '== Installation en un clic'
    OuvrirLaFenetre
    Cliquer 'Ubuntu avec niri…'
    Start-Sleep 1
    Capturer '1-page-ubuntu'
    $fin = CliquerEtAttendre 'Installer' 900
    Verifier 'la fenêtre annonce « Ubuntu est prêt »' ($fin -like '*Ubuntu est prêt*')
    Capturer '2-fini'
    Verifier 'Ubuntu est là' ((Distributions) -contains 'Ubuntu-niri')
    Verifier 'les deux raccourcis sont posés' (@($raccourcis | Where-Object { Test-Path $_ }).Count -eq 2)

    Write-Host '== Ouverture du bureau'
    function AttendreDevant([int] $secondes) {
        for ($i = 0; $i -lt 2 * $secondes -and [Essai.Entrees]::FenetreActive() -notlike 'Ubuntu niri*RAIL_WINDOW*'; $i++) { Start-Sleep -Milliseconds 500 }
        Write-Host "  Fenêtre active après $([int]($i / 2)) s : $([Essai.Entrees]::FenetreActive())"
        [Windows.Automation.AutomationElement]::RootElement.FindAll('Children', [Windows.Automation.Condition]::TrueCondition) |
            ForEach-Object { Write-Host "    ouverte : $($_.Current.Name) [$($_.Current.ClassName)]" }
        [Essai.Entrees]::FenetreActive() -like 'Ubuntu niri*RAIL_WINDOW*'
    }
    if (Bouton 'Ouvrir') { Cliquer 'Ouvrir' } else { Cliquer 'Fermer'; Start-Process $raccourcis[1] }
    Verifier 'le bureau passe devant' (AttendreDevant 90)
    $ici = (wsl.exe -d Ubuntu-niri --exec wslpath -u ($PSScriptRoot -replace '\\', '/')).Trim()
    $la = (wsl.exe -d Ubuntu-niri --exec wslpath -u ((Resolve-Path $Captures).Path -replace '\\', '/')).Trim()
    $ErrorActionPreference = 'Continue'   # sinon, une ligne écrite sur la sortie d'erreur arrête tout
    wsl.exe -d Ubuntu-niri --exec bash "$ici/essai-bureau.sh" $la 2>&1 | ForEach-Object {
        Write-Host "$_"
        if ("$_" -like 'MONTRER*') { Capturer '3-bureau-dans-windows' }
        if ("$_" -match '^TOUCHES (\w+)') {
            # Chaque nombre réunit la touche de Windows et son code matériel : c'est lui que WSLg transmet à Linux.
            $alt = 0x1238; $maj = 0x102A
            $touches = switch ($Matches[1]) {
                'T' { $alt, 0x5414 }
                'O' { $alt, 0x4F18 }
                'D' { $alt, 0x4420 }
                'F11' { $alt, 0x7A57 }
                'E' { $alt, $maj, 0x4512 }
                'Entree' { 0x0D1C }
            }
            Write-Host "  Fenêtre active : $([Essai.Entrees]::FenetreActive())"
            foreach ($options in 0, 2) {
                foreach ($t in $touches) { [Essai.Entrees]::keybd_event($t -shr 8, $t -band 0xFF, $options, [IntPtr]::Zero); Start-Sleep -Milliseconds 80 }
            }
        }
    }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Verifier 'le bureau passe tous ses contrôles' ($code -eq 0)

    Write-Host '== Ouverture par le raccourci'
    # Win+R, comme une personne : Windows ne donne le premier plan qu'à ce qui suit une vraie touche.
    foreach ($options in 0, 2) { foreach ($t in (0x5B, 0x5B), (0x52, 0x13)) { [Essai.Entrees]::keybd_event($t[0], $t[1], $options, [IntPtr]::Zero); Start-Sleep -Milliseconds 80 } }
    Start-Sleep 2
    [Windows.Forms.Clipboard]::SetText("`"$($raccourcis[1])`"")
    [Windows.Forms.SendKeys]::SendWait('^v'); Start-Sleep 1
    [Windows.Forms.SendKeys]::SendWait('{ENTER}')
    Verifier 'le bureau passe devant' (AttendreDevant 60)
    Start-Sleep 5
    Capturer '4-par-le-raccourci'
    foreach ($image in Get-ChildItem "$Captures\niri-*.png") {
        if ($CapturesDansLeJournal) {
            $bitmap = New-Object Drawing.Bitmap $image.FullName; $flux = New-Object IO.MemoryStream
            $bitmap.Save($flux, [Drawing.Imaging.ImageFormat]::Jpeg); $bitmap.Dispose()
            Write-Host "CAPTURE $($image.BaseName) $([Convert]::ToBase64String($flux.ToArray()))"
        }
    }

    Write-Host '== Mise à jour par-dessus'
    wsl.exe -d Ubuntu-niri --exec sh -c 'echo important > ~/Documents/a-garder.txt'
    Verifier 'elle réussit' ((Lancer '--silencieux --ubuntu') -eq 0)
    Verifier 'les fichiers sont toujours là' ("$(wsl.exe -d Ubuntu-niri --exec sh -c 'cat ~/Documents/a-garder.txt')".Trim() -eq 'important')

    Write-Host '== Retrait'
    Verifier 'il réussit' ((Lancer '--silencieux --ubuntu --retirer') -eq 0)
    Verifier 'les autres distributions sont intactes' ("$(Distributions)" -eq "$avant")
    Verifier 'il ne reste ni raccourci ni dossier' (-not (@($raccourcis) + "$env:LOCALAPPDATA\Taskbar-refont" | Where-Object { Test-Path $_ }))
    Terminer
}

Set-ItemProperty $avancee TaskbarAl 0 -Type DWord   # une barre à gauche, pour vérifier qu'elle y revient
Remove-ItemProperty $avancee ShowTaskViewButton -ErrorAction SilentlyContinue
$barreAvant = BarreWindows
Start-Sleep 2
Capturer '1-avant'

Write-Host '== Installation en un clic'
OuvrirLaFenetre
Capturer '2-fenetre'
$fin = CliquerEtAttendre 'Installer' 420
Verifier 'la fenêtre annonce « C''est prêt »' ($fin -like '*C''est prêt*')
Capturer '3-fini'
Cliquer 'Fermer'
VerifierInstallation

Write-Host '== Rendu'
Start-Sleep 8   # les tuiles des icônes arrivent quelques secondes après le mod
$themeAvant = [int](Reglage $themes SystemUsesLightTheme)
Theme 0
FigerLeVerre
Capturer '4-dock' 240
$ecran = [Windows.Forms.Screen]::PrimaryScreen.Bounds
foreach ($x in -60, -40, -20, 0) { Souris ($ecran.Width / 2 + $x) ($ecran.Height - 40); Start-Sleep -Milliseconds 100 }
Start-Sleep 2
Capturer '5-survol' 240
Verifier 'les icônes réagissent au survol' ((PixelsDifferents '4-dock' '5-survol') -gt 50)
Souris 10 10
Theme 1
Capturer '6-theme-clair' 240
Theme $themeAvant

Write-Host '== Nouvelle session'
RedemarrerLExplorateur
Start-Sleep 10
FigerLeVerre
Capturer '7-nouvelle-session' 240
Verifier 'la barre garde sa place à l''écran' (BarreVisible)

Write-Host '== Réinstallation par-dessus'
$avant = Reglage $cleAvant Avant
Verifier 'elle réussit' ((Lancer '--silencieux') -eq 0)
VerifierInstallation
Verifier 'l''état d''origine reste noté' ($avant -and (Reglage $cleAvant Avant) -ceq $avant)

Write-Host '== Retrait'
Verifier 'il réussit' ((Lancer '--silencieux --retirer') -eq 0)
Verifier 'la barre a ses réglages d''avant' ((BarreWindows) -eq $barreAvant)
Verifier 'le mod a quitté l''Explorateur' ((DllDansLExplorateur).Count -eq 0)
Verifier 'Windhawk est désinstallé' (-not (Get-Service Windhawk -ErrorAction SilentlyContinue))
Verifier 'il ne reste pas de réglages' (-not (Test-Path $cleMod) -and -not (Test-Path $cleAvant))
Verifier 'la barre d''origine est visible' (BarreVisible)
Capturer '8-retire' 240

Terminer
