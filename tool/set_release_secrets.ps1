# Run only from a trusted checkout. No secret is passed as a command argument.
$ErrorActionPreference = 'Stop'
$repo = 'sadinrain/JianZhang'
$gh = (Get-Command gh.exe -ErrorAction SilentlyContinue).Source
if (!$gh) { $gh = "$HOME\AppData\Local\JianZhangTools\bin\gh.exe" }
$info = & $gh api "repos/$repo" --hostname github.com | ConvertFrom-Json
if ($LASTEXITCODE -or $info.full_name -cne $repo -or $info.id -ne 1510628319 -or
    $info.owner.id -ne 52150706 -or !$info.permissions.admin) {
    throw 'Expected admin access to the original sadinrain/JianZhang repository.'
}
$environment = 'android-signing'
$url = "repos/$repo/environments/$environment"
$policy = & $gh api $url --hostname github.com | ConvertFrom-Json
if ($LASTEXITCODE -or !$policy.deployment_branch_policy.custom_branch_policies) {
    throw 'Signing environment is missing or unrestricted.'
}
$rules = & $gh api "$url/deployment-branch-policies" --hostname github.com | ConvertFrom-Json
$refs = @($rules.branch_policies | ForEach-Object { $_.type + ':' + $_.name })
if ($LASTEXITCODE -or $rules.total_count -ne 2 -or $refs -cnotcontains 'branch:main' -or $refs -cnotcontains 'tag:v*') {
    throw 'Expected only main and v* tags in the signing environment.'
}
$dir = Join-Path $HOME '.android\jianzhang'
$store = [IO.File]::ReadAllBytes("$dir\jianzhang-release.jks")
$password = [IO.File]::ReadAllText("$dir\release-password.txt").Trim()
if (!$store.Length -or !$password) { throw 'Missing signing material.' }
[Convert]::ToBase64String($store) | & $gh secret set JIANZHANG_KEYSTORE_BASE64 --repo "github.com/$repo" --env $environment
if ($LASTEXITCODE) { throw 'Keystore upload failed.' }
$password | & $gh secret set JIANZHANG_KEYSTORE_PASSWORD --repo "github.com/$repo" --env $environment
if ($LASTEXITCODE) { throw 'Password upload failed.' }
& $gh secret list --repo "github.com/$repo" --env $environment --json name
if ($LASTEXITCODE) { throw 'Cannot verify secret names.' }
