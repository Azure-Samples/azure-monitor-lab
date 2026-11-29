export function scenarioIdFromSearch(search, scenarios) {
  const value = new URLSearchParams(search).get('scenario');
  const id = Number(value?.trim() || 1);
  return scenarios.some((scenario) => scenario.id === id) ? id : 1;
}
