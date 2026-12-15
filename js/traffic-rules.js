/* Rregullat e përparësisë në kryqëzim.
 * Modul i pavarur: funksione të pastra, pa varësi nga Three.js ose ndërfaqja.
 */
(function (root) {
  "use strict";

  function merrBllokuesit(skenari, makinaId, teKaluara = []) {
    if (!skenari || !skenari.y || !Array.isArray(skenari.y[makinaId])) {
      return [];
    }
    return skenari.y[makinaId].filter((id) => !teKaluara.includes(id));
  }

  function merrTeLirat(skenari, teKaluara = []) {
    if (!skenari || !skenari.y || typeof skenari.y !== "object") {
      return [];
    }
    return Object.keys(skenari.y).filter(
      (id) => !teKaluara.includes(id) && merrBllokuesit(skenari, id, teKaluara).length === 0
    );
  }

  function llogaritRradhen(skenari) {
    if (!skenari || !skenari.y || typeof skenari.y !== "object") {
      return { radha: [], gabim: "Skenari nuk përmban rregulla të vlefshme." };
    }

    const teKaluara = [];
    const radha = [];
    const gjithsej = Object.keys(skenari.y);

    while (teKaluara.length < gjithsej.length) {
      const teLirat = merrTeLirat(skenari, teKaluara);
      if (teLirat.length === 0) {
        return {
          radha,
          gabim: "U zbulua varësi rrethore ose automjet me referencë të pavlefshme."
        };
      }
      radha.push(teLirat);
      teKaluara.push(...teLirat);
    }

    return { radha, gabim: null };
  }

  function validoSkenarin(skenari) {
    const gabimet = [];
    if (!skenari || !skenari.y || typeof skenari.y !== "object") {
      return ["Skenari duhet të ketë objektin 'y' me varësitë e automjeteve."];
    }

    const ids = Object.keys(skenari.y);
    for (const id of ids) {
      if (!Array.isArray(skenari.y[id])) {
        gabimet.push(`Varësitë për automjetin "${id}" duhet të jenë varg.`);
        continue;
      }
      for (const bllokuesi of skenari.y[id]) {
        if (!Object.prototype.hasOwnProperty.call(skenari.y, bllokuesi)) {
          gabimet.push(`Automjeti "${id}" referon automjetin që mungon: "${bllokuesi}".`);
        }
        if (bllokuesi === id) {
          gabimet.push(`Automjeti "${id}" nuk mund të jetë bllokues i vetvetes.`);
        }
      }
    }

    const rezultat = llogaritRradhen(skenari);
    if (rezultat.gabim) gabimet.push(rezultat.gabim);
    return gabimet;
  }

  const api = Object.freeze({
    merrBllokuesit,
    merrTeLirat,
    llogaritRradhen,
    validoSkenarin
  });

  root.TrafficRules = api;
  if (typeof module !== "undefined" && module.exports) {
    module.exports = api;
  }
})(typeof globalThis !== "undefined" ? globalThis : this);
