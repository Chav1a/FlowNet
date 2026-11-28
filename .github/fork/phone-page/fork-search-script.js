// Fork (Chav1a/NuvioTVOS): removing indexers and the global search options, which official
// NuvioTV keeps on the TV screen only.
$('deleteIndexer').onclick = e => {
  if (!editing.indexer || !confirm('Remove this source and its saved credentials from this profile?')) return;
  run(e.target, 'Saving…', async () => {
    const r = await api('/api/indexers/delete', { id: editing.indexer });
    $('indexerForm').classList.remove('open');
    await load();
    setStatus(r.message);
  });
};
function renderSettings() {
  const s = sources.settings;
  if (!s) return;
  $('sEnabled').checked = s.enabled;
  $('sSort').value = s.sort;
  $('sMinResolution').value = s.minResolution;
  $('sMaxSize').value = s.maxSizeGb;
  $('sMaxAge').value = s.maxAgeDays;
  $('sMaxResults').value = s.maxResults;
  $('sFetch').value = s.indexerResultsLimit;
  $('sFetch').options[0].textContent = 'Auto (' + s.autoIndexerResults + ')';
  $('sLowQuality').checked = s.excludeLowQuality;
  $('sFullDisc').checked = s.excludeFullDisc;
  $('sFallback').checked = s.indexerFallback;
  $('sDuplicates').checked = s.hideDuplicates;
  $('sReleaseNames').checked = s.showReleaseNames;
  $('sProgressive').checked = s.progressiveResults;
  $('sUserAgent').value = s.searchUserAgent;
  $('sUserAgent').placeholder = s.defaultUserAgent + ' (default)';
}
function settingsValue() {
  const number = id => parseInt($(id).value, 10) || 0;
  return { enabled: $('sEnabled').checked, sort: $('sSort').value, minResolution: number('sMinResolution'),
    maxSizeGb: number('sMaxSize'), maxAgeDays: number('sMaxAge'), maxResults: number('sMaxResults'),
    indexerResultsLimit: number('sFetch'), excludeLowQuality: $('sLowQuality').checked, excludeFullDisc: $('sFullDisc').checked,
    indexerFallback: $('sFallback').checked, hideDuplicates: $('sDuplicates').checked, showReleaseNames: $('sReleaseNames').checked,
    progressiveResults: $('sProgressive').checked, searchUserAgent: $('sUserAgent').value };
}
$('searchForm').onsubmit = e => {
  e.preventDefault();
  run(e.submitter || e.target, 'Saving…', async () => {
    const r = await api('/api/settings', settingsValue());
    await load();
    setStatus(r.message);
  });
};
