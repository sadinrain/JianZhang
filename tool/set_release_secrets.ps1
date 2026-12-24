# Run only from a trusted checkout. No secret is passed as a command argument.
$ErrorActionPreference = 'Stop'
$repo = 'sadinrain/JianZhang'
$gh = (Get-Command gh.exe -ErrorAction SilentlyContinue).Source
if (!$gh) { $gh = "$HOME\AppData\Local\JianZhangTools\bin\gh.exe" }
$info = & $gh api "repos/$repo" --hostname github.com | ConvertFrom-Json
if ($LASTEXITCODE -or $info.full_name -cne $repo -or !$info.private -or !$info.permissions.admin) {
    throw 'Expected admin access to the private repository sadinrain/JianZhang.'
}
$dir = Join-Path $HOME '.android\jianzhang'
$store = [IO.File]::ReadAllBytes("$dir\jianzhang-release.jks")
$password = [IO.File]::ReadAllText("$dir\release-password.txt").Trim()
if (!$store.Length -or !$password) { throw 'Missing signing material.' }
[Convert]::ToBase64String($store) | & $gh secret set JIANZHANG_KEYSTORE_BASE64 --repo "github.com/$repo" --app actions
if ($LASTEXITCODE) { throw 'Keystore upload failed.' }
$password | & $gh secret set JIANZHANG_KEYSTORE_PASSWORD --repo "github.com/$repo" --app actions
if ($LASTEXITCODE) { throw 'Password upload failed.' }
& $gh secret list --repo "github.com/$repo" --app actions --json name
if ($LASTEXITCODE) { throw 'Cannot verify secret names.' }
