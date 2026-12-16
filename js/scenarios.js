/* Skenarë mësimorë për kryqëzime. Varësitë y[A] tregojnë automjetet që A duhet t'i lërë të kalojnë. */
(function (root) {
  "use strict";
  const scenarios = [
    {t:'Përparësi nga e djathta',category:'Përparësia',cars:[['A','S','straight','sedan',0xd94f3d],['B','E','straight','suv',0x2d8fe0],['C','W','straight','moto',0xf2b134]],
      y:{A:['B'],B:[],C:['A']},
      r:{'A>B':'B vjen nga e djathta e A. Në kryqëzim pa shenja, ai që vjen nga e djathta ka përparësi.','C>A':'A vjen nga e djathta e C, ndaj C duhet të presë.'},
      ok:{B:'B kalon i pari: nga e djathta e tij nuk vjen askush.',A:'A kalon tani: B, që vinte nga e djathta, tashmë kaloi.',C:'C kalon i fundit: A, që vinte nga e djathta e tij, tashmë kaloi.'}},
    {t:'Shenja STOP në rrugën dytësore',category:'Shenjat',stop:'S',prio:['E','W'],cars:[['A','S','straight','truck',0xc0392b],['B','E','straight','van',0x2d8fe0],['C','W','straight','bus',0x2aa57a]],
      y:{A:['B','C'],B:[],C:[]},
      r:{'A>B':'A ka STOP: ndalon dhe i jep përparësi trafikut në rrugën kryesore.','A>C':'A ka STOP: duhet të presë edhe C që po lëviz në rrugën kryesore.'},
      ok:{B:'B lëviz në rrugën kryesore dhe nuk ka konflikt me automjetet e tjera.',C:'C lëviz në rrugën kryesore; A ende duhet të presë.',A:'A kalon pasi rruga kryesore është liruar.'}},
    {t:'Kthim majtas përballë drejt',category:'Kthimet',cars:[['A','S','left','sedan',0xd94f3d],['B','N','straight','van',0x7a5cd6],['C','E','straight','moto',0xf2b134]],
      y:{A:['B','C'],B:[],C:['B']},
      r:{'A>B':'A kthen majtas dhe duhet t’i japë përparësi trafikut përballë që vazhdon drejt.','A>C':'C vjen nga e djathta e A në këtë kryqëzim pa sinjalizim.','C>B':'B vjen nga e djathta e C.'},
      ok:{B:'B vazhdon drejt dhe nuk ka bllokues.',C:'C kalon pasi B, që i vinte nga e djathta, ka kaluar.',A:'A kthen majtas pasi ka kaluar trafiku me përparësi.'}},
    {t:'Semafor: jeshile kundër të kuqes',category:'Semaforët',cars:[['A','N','straight','sedan',0x2aa57a],['B','E','straight','suv',0xd94f3d],['C','S','left','van',0x2d8fe0]],
      y:{A:[],B:['A'],C:['A','B']},
      r:{'B>A':'B ka të kuqe dhe duhet të presë automjetin që ka sinjalin jeshil.','C>A':'C ka të kuqe; nuk lejohet të hyjë në kryqëzim.'},
      ok:{A:'A ka sinjal jeshil dhe kalon i pari.',B:'Pas ndërrimit të fazës, B kalon kur sinjali i tij lejon lëvizjen.',C:'C kalon pasi B ka liruar kryqëzimin dhe sinjali i lejon lëvizjen.'}},
    {t:'Shenja Jep përparësi',category:'Shenjat',yield:['S'],cars:[['A','S','straight','van',0xd94f3d],['B','E','straight','sedan',0x2d8fe0],['C','W','straight','suv',0x2aa57a]],
      y:{A:['B','C'],B:[],C:[]},
      r:{'A>B':'A ka shenjën Jep përparësi dhe duhet t’i lërë rrugë trafikut në rrugën kryesore.','A>C':'A duhet të presë edhe automjetin C në rrugën kryesore.'},
      ok:{B:'B është në rrugën me përparësi.',C:'C është në rrugën kryesore dhe mund të vazhdojë.',A:'A hyn pasi të dy automjetet në rrugën kryesore kanë kaluar.'}},
    {t:'Dalje nga rruga dytësore në T',category:'Përparësia',cars:[['A','S','left','sedan',0xd94f3d],['B','E','straight','bus',0x2d8fe0],['C','W','straight','truck',0x2aa57a]],
      y:{A:['B','C'],B:[],C:[]},
      r:{'A>B':'A del nga krahu dytësor dhe pret trafikun në rrugën kryesore.','A>C':'A duhet të presë edhe automjetin C në rrugën kryesore.'},
      ok:{B:'B vazhdon në rrugën kryesore.',C:'C vazhdon në rrugën kryesore pa konflikt me B.',A:'A futet në rrugë pasi trafiku kryesor kaloi.'}},
    {t:'Motori nga e djathta',category:'Përparësia',cars:[['A','S','straight','suv',0xd94f3d],['B','E','straight','moto',0xf2b134],['C','W','straight','sedan',0x2d8fe0]],
      y:{A:['B'],B:[],C:['A']},
      r:{'A>B':'Motori B vjen nga e djathta e A. Lloji i automjetit nuk ia heq përparësinë.','C>A':'A vjen nga e djathta e C.'},
      ok:{B:'Motori ka përparësi sipas pozicionit, jo sipas madhësisë së automjetit.',A:'A kalon pasi B ka kaluar.',C:'C kalon pasi A ka kaluar.'}},
    {t:'Kamioni kthen majtas',category:'Kthimet',cars:[['A','S','left','truck',0xd94f3d],['B','N','straight','sedan',0x2d8fe0],['C','E','straight','van',0x2aa57a]],
      y:{A:['B','C'],B:[],C:['B']},
      r:{'A>B':'Kamioni që kthen majtas duhet t’i japë përparësi trafikut përballë që vazhdon drejt.','A>C':'C vjen nga e djathta e A në këtë kryqëzim pa shenja.','C>B':'B vjen nga e djathta e C.'},
      ok:{B:'B vazhdon drejt.',C:'C kalon pasi B ka kaluar.',A:'Kamioni kthen pasi rruga është e lirë.'}},
    {t:'Tre automjete pa shenja',category:'Përparësia',cars:[['A','S','straight','sedan',0xd94f3d],['B','E','straight','truck',0x2d8fe0],['C','W','straight','bus',0x2aa57a]],
      y:{A:['B'],B:[],C:['A']},
      r:{'A>B':'B vjen nga e djathta e A.','C>A':'A vjen nga e djathta e C.'},
      ok:{B:'B kalon i pari sipas përparësisë nga e djathta.',A:'A kalon pasi B liroi kryqëzimin.',C:'C kalon i fundit.'}},
    {t:'STOP përballë rrugës kryesore',category:'Shenjat',stop:'E',prio:['S','W'],cars:[['A','E','straight','van',0xd94f3d],['B','S','straight','sedan',0x2d8fe0],['C','W','straight','suv',0x2aa57a]],
      y:{A:['B','C'],B:[],C:['B']},
      r:{'A>B':'A ka STOP dhe duhet të presë automjetet në rrugën kryesore.','A>C':'A duhet të presë trafikun në rrugën kryesore.','C>B':'C duhet t’i japë përparësi B-së që vjen nga e djathta në kryqëzim.'},
      ok:{B:'B kalon i pari sipas përparësisë nga e djathta.',C:'C kalon pasi B ka liruar kryqëzimin.',A:'A kalon pasi ka ndaluar dhe ka lëshuar të gjithë trafikun në rrugën kryesore.'}},
    {t:'Përparësi përballë në kthim majtas',category:'Kthimet',cars:[['A','N','left','suv',0xd94f3d],['B','S','straight','bus',0x2d8fe0],['C','E','straight','moto',0xf2b134]],
      y:{A:['B','C'],B:[],C:['B']},
      r:{'A>B':'A kthen majtas dhe pret automjetin B që vjen përballë drejt.','A>C':'A duhet t’i japë përparësi edhe C-së që vjen nga e djathta.','C>B':'B vjen nga e djathta e C në konfigurimin e paraqitur.'},
      ok:{B:'B vazhdon drejt dhe ka përparësi ndaj kthimit majtas.',C:'C kalon pasi B ka kaluar.',A:'A përfundon kthimin majtas pasi kanë kaluar B dhe C.'}},
    {t:'Automjet emergjence në rrugë',category:'Situata të veçanta',cars:[['A','S','straight','sedan',0xd94f3d],['B','E','straight','van',0x2d8fe0],['C','W','straight','truck',0x2aa57a]],
      y:{A:['B'],B:[],C:['A']},
      r:{'A>B':'Në këtë skenar mësimor supozohet se B është automjet emergjence me sinjale aktive; drejtuesit e tjerë duhet t’ia lehtësojnë kalimin në mënyrë të sigurt.','C>A':'A vjen nga e djathta e C.'},
      ok:{B:'Automjeti i emergjencës kalon i pari; të tjerët krijojnë hapësirë pa rrezikuar.',A:'A kalon pasi automjeti i emergjencës ka kaluar.',C:'C kalon pasi A ka kaluar.'}}
  ];
  const frozenScenarios = Object.freeze(scenarios.map((scenario) => {
    scenario.cars.forEach((car) => Object.freeze(car));
    Object.freeze(scenario.cars);
    Object.values(scenario.y).forEach((dependencies) => Object.freeze(dependencies));
    Object.freeze(scenario.y);
    Object.freeze(scenario.r);
    Object.freeze(scenario.ok);
    if (scenario.prio) Object.freeze(scenario.prio);
    if (scenario.yield) Object.freeze(scenario.yield);
    return Object.freeze(scenario);
  }));
  root.AR_SCENARIOS = frozenScenarios;
  if (typeof module !== "undefined" && module.exports) module.exports = frozenScenarios;
})(typeof globalThis !== "undefined" ? globalThis : this);
