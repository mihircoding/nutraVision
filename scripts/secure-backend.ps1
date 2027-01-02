# Secures the live backend before release. Run from the project folder on Windows:
#
#   powershell -ExecutionPolicy Bypass -File scripts\secure-backend.ps1
#
# 1. Gives the demo accounts a new password (the one in supabase/seed.sql is public) and signs out old sessions.
# 2. Deploys the current food-search, analyze-food, analyze-menu and analyze-text functions and removes the old Gemini keys.
# 3. Saves the project URL and public key as GitHub secrets, for the "Keep Supabase awake" check and Appetize builds.
#
# You type the password at a hidden prompt. It goes only to Supabase, through a temporary file that is deleted
# at the end. Running it again is safe.

param(
    [string]$Ref = "fhuqvjediuhpjzflskgo",
    [string]$Repo = "mihircoding/nutraVision"
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }
# npx.cmd, not npx: npm's npx.ps1 loses the arguments when it's called with @args from a script.
function Sb { & npx.cmd -y supabase @args; if ($LASTEXITCODE -ne 0) { throw "supabase $($args[0]) $($args[1]) failed" } }
function Test-Login { & cmd.exe /c "npx.cmd -y supabase whoami >nul 2>nul"; $LASTEXITCODE -eq 0 }
function Test-GitHub { & cmd.exe /c "gh secret list --repo $Repo >nul 2>nul"; $LASTEXITCODE -eq 0 }
function Plain($secure) {
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

Step "1/5  Log in to Supabase"
if (Test-Login) {
    Write-Host "Already logged in."
} else {
    Write-Host "A browser tab opens. If it shows a code, paste it here."
    Sb login
    if (-not (Test-Login)) { throw "The Supabase login didn't work" }
}

# Read everything that's needed before changing anything.
# The list also holds the secret service key, so it's never printed; only the public one is used.
$keys = (Sb projects api-keys "--remote=$Ref" --output json) -join "`n" | ConvertFrom-Json
$anon = @($keys | Where-Object { $_.name -eq "anon" })[0].api_key
if (-not $anon) { throw "Couldn't find the project's anon key" }
$secrets = (Sb secrets list "--remote=$Ref" --output json) -join "`n" | ConvertFrom-Json
$gemini = @($secrets | Where-Object { $_.name -like "GEMINI_*" } | ForEach-Object { $_.name })
Write-Host "Supabase is ready."

Step "2/5  Choose a new password for the demo accounts"
Write-Host "At least 10 letters and digits. Keep it: Apple's reviewers need it to sign in."
while ($true) {
    $password = Plain (Read-Host "New demo password" -AsSecureString)
    if ($password -cnotmatch '^[A-Za-z0-9]{10,64}$') { Write-Host "Use 10 to 64 letters and digits only." -ForegroundColor Yellow; continue }
    if ($password -ceq (Plain (Read-Host "Type it again" -AsSecureString))) { break }
    Write-Host "Those didn't match. Try again." -ForegroundColor Yellow
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ("nutravision-" + [Guid]::NewGuid())
New-Item -ItemType Directory $temp | Out-Null
try {
    Step "3/5  Change the demo password and sign out old sessions"
    $sql = Join-Path $temp "password.sql"
    [IO.File]::WriteAllText($sql, @"
with changed as (
  update auth.users
     set encrypted_password = extensions.crypt('$password', extensions.gen_salt('bf'))
   where email like '%@nutravision.demo'
  returning id
), signed_out as (
  delete from auth.sessions where user_id in (select id from changed) returning 1
)
select count(*) as demo_accounts_changed from changed;
"@)
    Sb db query "--remote=$Ref" --file $sql --yes

    Step "4/5  Deploy the food functions and remove the Gemini keys"
    Sb functions deploy food-search analyze-food analyze-menu analyze-text "--remote=$Ref" --use-api --yes
    if ($gemini) { Sb secrets unset @gemini "--remote=$Ref" --yes }

    # Last, so that a GitHub problem can't hold up securing the server.
    Step "5/5  Save the project URL and public key for GitHub"
    if (-not (Test-GitHub)) {
        Write-Host "The server is secured. GitHub needs a login too: copy the code it shows, press Enter, and paste it in the browser."
        & gh auth login --hostname github.com --git-protocol https --web
        if (-not (Test-GitHub)) { throw "The GitHub login didn't work. The server is already secured; only the GitHub secrets are missing" }
    }
    $envFile = Join-Path $temp "github.env"
    [IO.File]::WriteAllText($envFile, "SUPABASE_URL=https://$Ref.supabase.co`nSUPABASE_ANON_KEY=$anon`n")
    & gh secret set --repo $Repo --env-file $envFile
    if ($LASTEXITCODE -ne 0) { throw "gh secret set failed" }
} finally {
    Remove-Item -Recurse -Force $temp
}

Write-Host "`nAll done. Go back to Claude and choose 'Done, continue'." -ForegroundColor Green
