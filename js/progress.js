/* Ruajtja e progresit të lojës në pajisje. */
(function (root) {
  "use strict";
  const KEY = "ar-kryqezimi:progresi";
  const VERSION = 1;

  function normalizo(vlera, numerSkenaresh) {
    if (!Array.isArray(vlera)) return Array(numerSkenaresh).fill(null);
    return Array.from({ length: numerSkenaresh }, (_, index) => {
      const yje = vlera[index];
      return Number.isInteger(yje) && yje >= 1 && yje <= 3 ? yje : null;
    });
  }

  function lexo(numerSkenaresh) {
    try {
      const raw = root.localStorage.getItem(KEY);
      if (!raw) return Array(numerSkenaresh).fill(null);
      const data = JSON.parse(raw);
      if (!data || data.version !== VERSION) return Array(numerSkenaresh).fill(null);
      return normalizo(data.results, numerSkenaresh);
    } catch (error) {
      return Array(numerSkenaresh).fill(null);
    }
  }

  function ruaj(results, numerSkenaresh) {
    try {
      root.localStorage.setItem(KEY, JSON.stringify({
        version: VERSION,
        results: normalizo(results, numerSkenaresh),
        updatedAt: new Date().toISOString()
      }));
      return true;
    } catch (error) {
      return false;
    }
  }

  function pastro() {
    try {
      root.localStorage.removeItem(KEY);
      return true;
    } catch (error) {
      return false;
    }
  }

  root.ARProgress = Object.freeze({ lexo, ruaj, pastro });
  if (typeof module !== "undefined" && module.exports) {
    module.exports = { lexo, ruaj, pastro, normalizo };
  }
})(typeof globalThis !== "undefined" ? globalThis : this);
