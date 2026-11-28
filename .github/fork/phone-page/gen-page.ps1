param([string]$Ref, [string]$Out)
# Builds the phone page from official NuvioTV's UsenetSourcesWebPage.kt and UsenetRankingWebPage.kt
# templates with the official English strings (res/values). Output is then edited by hand for the fork.
$ref = Join-Path $Ref "app\src\main"
$strings = @{}
foreach ($f in Get-ChildItem "$ref\res\values" -Filter *.xml) {
    [xml]$x = Get-Content $f.FullName -Raw -Encoding UTF8
    foreach ($s in $x.resources.string) { $strings[$s.name] = $s.InnerText }
}
function Unescape([string]$v) {
    $v = $v.Trim()
    if ($v.StartsWith('"') -and $v.EndsWith('"')) { $v = $v.Substring(1, $v.Length - 2) }
    return $v.Replace("\'", "'").Replace('\"', '"').Replace('\n', "`n").Replace('\@', '@').Replace('\?', '?')
}
function S([string]$k) { (Unescape $strings[$k]).Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;').Replace("'",'&#39;') }
function Js([string]$k) { (Unescape $strings[$k]).Replace('\','\\').Replace("'","\'").Replace("`n",'\n').Replace('<','\x3c') }
function J([string]$k) { (ConvertTo-Json (Unescape $strings[$k]) -Compress).Replace('<','\u003c') }
function Body([string]$file, [string]$startMarker) {
    $t = Get-Content "$ref\java\com\nuvio\tv\core\server\$file" -Raw -Encoding UTF8
    $i = $t.IndexOf($startMarker); $i = $t.IndexOf('"""', $i) + 3
    $e = $t.IndexOf('""".trimIndent()', $i)
    return $t.Substring($i, $e - $i)
}
function Fill([string]$t) {
    $t = [regex]::Replace($t, '\$\{s\(R\.string\.(\w+)\)\}', { param($m) S $m.Groups[1].Value })
    $t = [regex]::Replace($t, '\$\{js\(R\.string\.(\w+)\)\}', { param($m) Js $m.Groups[1].Value })
    $t = [regex]::Replace($t, '\$\{j\(R\.string\.(\w+)\)\}', { param($m) J $m.Groups[1].Value })
    $t = $t.Replace('${context.getString(R.string.app_name).html()}', (S 'app_name'))
    $t = $t.Replace('${DEFAULT_API_PATH}', '/api').Replace('${UsenetSourcesConfigServer.TOKEN_HEADER}', 'x-setup-token')
    $t = $t.Replace('${UsenetSourcesConfigServer.ADD_PARAM}', 'a').Replace('${UsenetSourcesConfigServer.ADD_PROVIDER}', 'provider')
    $t = $t.Replace('${UsenetSourcesConfigServer.ADD_INDEXER}', 'indexer').Replace('${UsenetSourcesConfigServer.OPEN_RANKING}', 'ranking')
    $t = $t.Replace("%1`${'`$'}d", '%1$d')
    return $t
}
$priorities = (1..5 | % {
    $label = if ($_ -eq 1) { (Unescape $strings['usenet_priority_highest']).Replace('%1$d', "$_") } elseif ($_ -eq 5) { (Unescape $strings['usenet_priority_lowest']).Replace('%1$d', "$_") } else { "$_" }
    "<option value=""$_"">$label</option>" }) -join ''
$fetch = ((-1, 0, 100, 200, 500, 1000) | % {
    $label = if ($_ -eq -1) { S 'usenet_fetch_default' } elseif ($_ -eq 0) { S 'usenet_fetch_unlimited' } else { "$_" }
    "<option value=""$_"">$label</option>" }) -join ''
$page = Body 'UsenetSourcesWebPage.kt' 'return """'
$style = Body 'UsenetRankingWebPage.kt' 'val style'
$panel = Body 'UsenetRankingWebPage.kt' 'fun panel('
$script = Body 'UsenetRankingWebPage.kt' 'fun script('
$page = $page.Replace('${UsenetRankingWebPage.style}', $style).Replace('${UsenetRankingWebPage.panel(context)}', $panel).Replace('${UsenetRankingWebPage.script(context)}', $script)
$page = $page.Replace('$priorities', $priorities).Replace('$fetchLimits', $fetch)
$page = Fill $page
$left = [regex]::Matches($page, '\$\{[^}]*\}') | % Value | Sort -Unique
if ($left) { Write-Host "UNRESOLVED:"; $left }
[IO.File]::WriteAllText($Out, $page.Replace("`r`n", "`n").Trim() + "`n", (New-Object Text.UTF8Encoding($false)))
Write-Host "wrote $Out $((Get-Item $Out).Length) bytes"
