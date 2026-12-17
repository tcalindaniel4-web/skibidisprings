param([Parameter(Mandatory)][string]$ExpectedCommit)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    function Read-GitValue {
        $result = & git @args
        if ($LASTEXITCODE -ne 0) { throw "Git a esuat: $args" }
        return $result
    }
    if ((Read-GitValue branch --show-current) -ne 'main') { throw 'Foloseste main.' }
    if (Read-GitValue status --porcelain) { throw 'Exista modificari locale.' }
    Read-GitValue fetch origin main
    $head = Read-GitValue rev-parse HEAD
    if ($head -ne (Read-GitValue rev-parse origin/main) -or $ExpectedCommit -ne $head) {
        throw 'HEAD, origin/main si commitul verificat trebuie sa coincida.'
    }
    $rojo = 'tools/rojo-7.8.0/rojo.exe'
    if (!(Test-Path $rojo)) { $rojo = (Get-Command rojo -CommandType Application).Source }
    node tools/check.cjs
    if ($LASTEXITCODE -ne 0) { throw 'Verificarea a esuat.' }
    # Serve a frozen copy so later edits or checkouts cannot reach Team Create.
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('ssr-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $temp | Out-Null
    $zip = Join-Path $temp 'source.zip'
    Read-GitValue archive --format=zip --output=$zip HEAD src assets default.project.json
    Expand-Archive -LiteralPath $zip -DestinationPath $temp
    $path = Join-Path $temp 'default.project.json'
    $config = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    $config.servePlaceIds = @(129525890351031L)
    $config.name = "TeamCreate-$head"
    [IO.File]::WriteAllText($path, ($config | ConvertTo-Json -Depth 20))
    & $rojo serve $path --port 34873
    if ($LASTEXITCODE -ne 0) { throw 'Rojo a esuat.' }
} finally {
    Pop-Location
}
