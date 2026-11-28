param([string]$In, [string]$Out)
# Fork edits on the generated official page: no Providers tab (upstream NuvioTVOS manages NNTP
# servers), Enabled and Delete for indexers, and a Search results panel for the global options.
$script:t = [IO.File]::ReadAllText($In)
function Cut([string]$pattern) {
    $before = $script:t
    $script:t = [regex]::Replace($script:t, $pattern, '', 'Singleline')
    if ($before -eq $script:t) { throw "no change: $pattern" }
}
function Put([string]$old, [string]$new) {
    if (-not $script:t.Contains($old)) { throw "missing: $old" }
    $i = $script:t.IndexOf($old)
    $script:t = $script:t.Substring(0, $i) + $new + $script:t.Substring($i + $old.Length)
}
function Find([string]$pattern) {
    $m = [regex]::Match($script:t, $pattern, 'Singleline')
    if (-not $m.Success) { throw "not found: $pattern" }
    return $m.Value
}

# Tabs
Put (Find '<div class="tabs">.*?</div>') @'
<div class="tabs">
    <button class="tab active" type="button" data-tab="indexers">Indexers</button>
    <button class="tab" type="button" data-tab="search">Search results</button>
    <button class="tab" type="button" data-tab="ranking">Sorting</button>
  </div>
'@
# Providers panel out; Indexers is the first panel.
Cut '  <div id="panel-providers">.*?(?=  <div id="panel-indexers" hidden>)'
Put '<div id="panel-indexers" hidden>' '<div id="panel-indexers">'
# Indexer form: Enabled and Delete (the Android TV screen has both; its phone page does not).
$priority = Find '<select id="iPriority">.*?</select>\s*<div class="hint">.*?</div>'
Put $priority ($priority + "`n      <label class=""check""><input type=""checkbox"" id=""iEnabled""> Enabled</label>")
Put '<button class="btn" type="button" id="testIndexer">' ('<button class="btn" type="button" id="deleteIndexer">Delete</button>' + "`n        " + '<button class="btn" type="button" id="testIndexer">')

# Search results panel: the global options of official NuvioTV's Built-in Usenet settings, with its wording.
$search = Get-Content (Join-Path $PSScriptRoot 'fork-search-panel.html') -Raw
Put '<div id="panel-ranking" hidden>' ($search.TrimEnd() + "`n`n" + '<div id="panel-ranking" hidden>')

# Script: provider code out.
Cut "  \`$\('providerList'\)\.innerHTML.*?None yet\.</div>';\n"
Cut "  document\.querySelectorAll\('\[data-provider\]'\)[^\n]*\n"
Cut "function openProvider\(p\) \{.*?\n\}\n"
Cut "function providerValue\(\) \{.*?\n\}\n"
Cut "\`$\('pTls'\)\.onchange = \(\) => \{.*?\n\};\n"
Cut "\`$\('testProvider'\)\.onclick = .*?\n\}\);\n"
Cut "\`$\('providerForm'\)\.onsubmit = e => \{.*?\n\};\n"
Cut "\`$\('addProvider'\)\.onclick = \(\) => openProvider\(null\);\n"
Cut "  if \(addOnOpen === 'provider'\) openProvider\(null\);\n"
Put "`$('panel-providers').hidden = tab.dataset.tab !== 'providers';" "`$('panel-search').hidden = tab.dataset.tab !== 'search';"
# Indexer Enabled and Delete, and the search options.
$fetch = Find "  \`$\('iFetchLimit'\)\.value = [^\n]*\n"
Put $fetch ($fetch + "  `$('iEnabled').checked = x ? x.enabled : true;`n  `$('deleteIndexer').hidden = !x;`n")
Put "priority: parseInt(`$('iPriority').value, 10), fetchResultsLimit:" "enabled: `$('iEnabled').checked, priority: parseInt(`$('iPriority').value, 10), fetchResultsLimit:"
Put "  render();`n  await loadRanking();" "  render();`n  renderSettings();`n  await loadRanking();"
$script = Get-Content (Join-Path $PSScriptRoot 'fork-search-script.js') -Raw
Put "load().then(() => {" ($script.TrimEnd() + "`nload().then(() => {")

foreach ($gone in 'provider', 'pName', 'pHost') { if ($script:t -match "'$gone") { } }
if ($script:t -match 'openProvider|providerForm|panel-providers|pTls') { throw 'provider code left' }
[IO.File]::WriteAllText($Out, $script:t, (New-Object Text.UTF8Encoding($false)))
Write-Host "wrote $Out"
