/* Të dhënat e skenarëve të kryqëzimit.
 * Ky modul nuk varet nga Three.js dhe mund të testohet veçmas me Node.js.
 */
(function (root) {
  "use strict";

  const scenarios = [
{t:'Përparësi nga e djathta',cars:[['A','S','straight','sedan',0xd94f3d],['B','E','straight','suv',0x2d8fe0],['C','W','straight','moto',0xf2b134]],
 y:{A:['B'],B:[],C:['A']},
 r:{'A>B':'B vjen nga e djathta e A. Në kryqëzim pa shenja, ai që vjen nga e djathta ka përparësi.','C>A':'A vjen nga e djathta e C, ndaj C duhet të presë.'},
 ok:{B:'B kalon i pari: nga e djathta e tij nuk vjen askush.',A:'A kalon tani: B, që vinte nga e djathta, tashmë kaloi.',C:'C kalon i fundit: A, që vinte nga e djathta e tij, tashmë kaloi.'}},
{t:'Shenja STOP',stop:'S',prio:['E','W'],cars:[['A','S','straight','truck',0xc0392b],['B','E','straight','van',0x2d8fe0],['C','W','straight','bus',0x2aa57a]],
 y:{A:['B','C'],B:[],C:[]},
 r:{'A>B':'A ka STOP: ndalon dhe i jep përparësi B, që është në rrugën kryesore.','A>C':'A ka STOP: ndalon dhe i jep përparësi C, që është në rrugën kryesore.'},
 ok:{B:'B kalon: është në rrugën kryesore dhe nuk pret askënd.',C:'C kalon: rruga kryesore ka përparësi. B dhe C nuk e pengojnë njëri-tjetrin.',A:'A kalon i fundit: ndaloi te STOP dhe rruga kryesore u lirua.'}},
{t:'Kthim majtas',cars:[['A','S','left','sedan',0xd94f3d],['B','N','straight','van',0x7a5cd6],['C','E','straight','moto',0xf2b134]],
 y:{A:['B','C'],B:[],C:['B']},
 r:{'A>B':'A kthen majtas: i jep përparësi makinës që vjen përballë (B).','A>C':'C vjen nga e djathta e A, ndaj ka përparësi.','C>B':'B vjen nga e djathta e C, ndaj C pret.'},
 ok:{B:'B kalon i pari: drejt dhe pa askënd nga e djathta.',C:'C kalon: B, që vinte nga e djathta, tashmë kaloi.',A:'A kthen majtas i fundit: B dhe C kaluan.'}}
];

  const frozenScenarios = Object.freeze(scenarios.map((scenario) => {
    scenario.cars.forEach((car) => Object.freeze(car));
    Object.freeze(scenario.cars);
    Object.values(scenario.y).forEach((dependencies) => Object.freeze(dependencies));
    Object.freeze(scenario.y);
    Object.freeze(scenario.r);
    Object.freeze(scenario.ok);
    if (scenario.prio) Object.freeze(scenario.prio);
    return Object.freeze(scenario);
  }));

  root.AR_SCENARIOS = frozenScenarios;
  if (typeof module !== "undefined" && module.exports) {
    module.exports = frozenScenarios;
  }
})(typeof globalThis !== "undefined" ? globalThis : this);
