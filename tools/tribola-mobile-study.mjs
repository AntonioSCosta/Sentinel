// node tools/tribola-mobile-study.mjs 256 > docs/tribola-mobile/runs.csv
import { marchingColumn } from '../src/tactical/proto/setup.js';
import { create, deploy, signal, score, allies, foes, find, fallback } from '../prototypes/tribola-mobile/scenario.js';

const variants = {
  base:{}, early:{x:50}, late:{x:105}, ridge:{plan:'ridge'}, open:{plan:'open'},
  lead:{focus:'vanguarda'}, commit:{reserve:false}, stand:{hold:true}, peel:{peel:true},
  out8:{leave:8}, out20:{leave:20}, out40:{leave:40}, pursue:{pursue:true},
  press:{press:'retaguarda'}, pressV:{press:'retaguarda',reserve:false}, pressLead:{press:'vanguarda'},
  smaller:{extra:-2}, larger:{extra:2}, warriors:{swap:'guerreiro'}, slings:{swap:'fundeiro'},
};
function run(seed, {x=76,plan='pincer',focus='velites',reserve=true,hold,peel,leave,pursue,extra,swap,press}) {
  const band = deploy(plan), column = marchingColumn(seed);
  if (extra) for (const g of column) if (g.role === 'legionario') g.men += extra;
  if (swap) for (const g of band) if (g.id !== 'viriato') g.role = swap;
  const s = create(seed,band,column), b = s.battle;
  while (!b.over && find(s,'velites').x < x && b.t < 90) s.tick();
  if (!b.over) {
    if (hold) s.order({type:'sinal'});
    else signal(s,focus,reserve);
  }
  const start = b.tick;
  let exit = null, pressed = false;
  while (!b.over) {
    const age = b.tick-start;
    if (peel && exit === null && age === 80) for (const g of allies(s)) if (g.role === 'guerreiro' && g.id !== 'viriato') fallback(s,g);
    const r = score(s);
    if (press && !pressed && r.broken && !r.extra && exit === null && age < 600) {
      pressed = true;
      for (const g of allies(s)) if ((!reserve || g.id !== 'viriato') && foes(s).some(t=>t.id===press))
        s.order({group:g.id,type:'atacar',target:press});
    }
    const done = (r.broken && (!press || r.extra)) || age >= 600;
    if (exit === null && !pursue && (leave ? age >= leave*10 : done)) {
      if (allies(s).length) s.order({type:'retirar-bando'});
      exit = age;
    }
    if (pursue && age > 0 && age%20 === 0) {
      const t = foes(s).find(g => g.id === focus) ?? foes(s)[0];
      if (t) for (const g of allies(s)) if (!g.engaged && g.id !== 'viriato') s.order({type:'atacar',group:g.id,target:t.id});
    }
    s.tick();
  }
  const {outcome, us, them, held, safe, broken, success} = score(s);
  for (const a of [us,them]) {
    if (a.start !== a.alive+a.fled+a.dead+a.escaped+a.withdrawn) throw Error('ledger');
  }
  const {signalAt,signalSurprised,refused,broke,responses} = s.stats;
  return [s.variant,signalAt,signalSurprised,exit === null ? '' : exit/10,outcome,+success,+broken,+score(s).extra,+safe,held,
    us.dead,us.fled,us.withdrawn,them.dead,them.fled,broke.filter(g=>g.side==='romanos').length,
    +responses.some(r=>r.type==='persegue'),refused,b.t];
}
console.log('strategy,seed,column,signal,surprised,exitDelay,outcome,success,broken,extra,leader,held,dead,fled,out,romanDead,romanFled,romanBreaks,chased,refused,time');
for (const [name,opts] of Object.entries(variants)) {
  for (let seed=1;seed<=Number(process.argv[2]||256);seed++) console.log([name,seed,...run(seed,opts)].join(','));
}
