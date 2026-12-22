# Essaie l'installateur sur un vrai Windows : installe d'un clic, contrôle, puis retire.
# À lancer sur une machine jetable (celle du workflow) : Windhawk y est installé puis désinstallé.
param(
    [Parameter(Mandatory)] [string] $Exe,
    [Parameter(Mandatory)] [string] $Captures,
    [switch] $CapturesDansLeJournal
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing, System.Windows.Forms, UIAutomationClient, UIAutomationTypes
Add-Type -Namespace Essai -Name Clavier -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte touche, byte scan, uint options, IntPtr info);
'@

$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force $Captures | Out-Null
$journal = "$env:windir\Logs\Taskbar-refont.log"
$cleMod = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods\macos-style-dock'
$cleAvant = 'HKLM:\SOFTWARE\Taskbar-refont'
$avancee = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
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

function VerifierInstallation {
    $differents = ReglagesDifferents
    Verifier "les $(@($attendus.PSObject.Properties).Count) réglages sont en place $differents" ($differents.Count -eq 0)
    Verifier 'le mod est activé' ((Reglage $cleMod Disabled) -eq 0)
    Verifier 'le service Windhawk tourne' ((Get-Service Windhawk).Status -eq 'Running')
    Verifier 'le mod est chargé dans l''Explorateur' ((DllDansLExplorateur).Count -ge 1)
    Verifier 'la barre est centrée, sans Recherche ni Vue des tâches' ((BarreWindows) -eq '1|0|0')
}

Write-Host '== Machine'
Write-Host (Get-CimInstance Win32_OperatingSystem | ForEach-Object { "$($_.Caption) $($_.Version)" })
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
    Write-Host 'Explorateur absent : je le lance.'
    Start-Process explorer
    Start-Sleep 10
}
Get-Process explorer | ForEach-Object { Write-Host "Explorateur : processus $($_.Id), session $($_.SessionId) (ici : $((Get-Process -Id $PID).SessionId))" }
Set-ItemProperty $avancee TaskbarAl 0 -Type DWord   # une barre à gauche, pour vérifier qu'elle y revient
Remove-ItemProperty $avancee ShowTaskViewButton -ErrorAction SilentlyContinue
$barreAvant = BarreWindows
Start-Sleep 2
Capturer '1-avant'

Write-Host '== Installation en un clic'
$fenetre = Start-Process $Exe -PassThru
$parPid = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ProcessIdProperty), $fenetre.Id
function Textes {
    $racine = [Windows.Automation.AutomationElement]::RootElement.FindFirst('Children', $parPid)
    if ($racine) { @($racine.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition)) }
}
function Bouton([string] $nom) {
    Textes | Where-Object { $_.Current.Name -eq $nom -and $_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' } | Select-Object -First 1
}
for ($i = 0; $i -lt 60 -and -not (Bouton 'Installer'); $i++) { Start-Sleep -Milliseconds 500 }
Start-Sleep 1
Capturer '2-fenetre'
$chrono = [Diagnostics.Stopwatch]::StartNew()
(Bouton 'Installer').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
$derniere = ''
while ($chrono.Elapsed.TotalSeconds -lt 420 -and -not (Bouton 'Fermer')) {
    $etape = (Textes | Where-Object { $_.Current.Name -like '*…' } | Select-Object -First 1).Current.Name
    if ($etape -and $etape -ne $derniere) { Write-Host "  $([int]$chrono.Elapsed.TotalSeconds) s  $etape"; $derniere = $etape }
    Start-Sleep -Milliseconds 250
}
$fin = @(Textes | ForEach-Object { $_.Current.Name }) -join ' / '
Write-Host "  $([int]$chrono.Elapsed.TotalSeconds) s  $fin"
Verifier 'la fenêtre annonce « C''est prêt »' ($fin -like '*C''est prêt*')
Capturer '3-fini'
$bouton = Bouton 'Fermer'
if ($bouton) { $bouton.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
VerifierInstallation

Write-Host '== Rendu'
Start-Sleep 8   # les tuiles des icônes arrivent quelques secondes après le mod
foreach ($options in 0, 2) {   # Win+Ctrl+Maj+G fige le verre, sinon la barre est absente des captures
    $touches = 0x5B, 0x11, 0x10, 0x47
    if ($options) { [array]::Reverse($touches) }
    foreach ($t in $touches) { [Essai.Clavier]::keybd_event($t, 0, $options, [IntPtr]::Zero) }
}
Start-Sleep 2
Capturer '4-dock' 240
$ecran = [Windows.Forms.Screen]::PrimaryScreen.Bounds
[Windows.Forms.Cursor]::Position = New-Object Drawing.Point ([int]($ecran.Width / 2)), ($ecran.Height - 40)
Start-Sleep 2
Capturer '5-survol' 240
[Windows.Forms.Cursor]::Position = New-Object Drawing.Point 10, 10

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
Start-Sleep 3
Capturer '6-retire' 240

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

Write-Host '== Journal'
Get-Content $journal -Encoding UTF8 | ForEach-Object { Write-Host "  $_" }
if ($script:echecs) { Write-Host "::error::$($script:echecs) contrôle(s) en échec"; exit 1 }
Write-Host 'Tout est bon.'
