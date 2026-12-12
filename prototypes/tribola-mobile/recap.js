// A presentation ledger. Events describe actions, never credit an unrecorded kill.
import { find, score, objective } from './scenario.js';

const actionKeys = {flanco:'flank', carga:'charge', salva:'volley'};

export function ledger() {
  const events = new Map();
  function record({type, group}) {
    const action = actionKeys[type];
    if (!action) return;
    if (!events.has(group)) events.set(group, {});
    const row = events.get(group);
    row[action] = (row[action] || 0) + 1;
  }
  function contribution(g) {
    const tally = events.get(g.id) || {};
    const action = ['flank','volley','charge'].find(k => tally[k]);
    if (action) return {id:g.id, action, n:tally[action]};
    const state = g.left === 'retirou' ? 'returned' : g.left === 'morto' ? 'lostBand' :
      g.left === 'fugiu' || g.state === 'debandada' ? 'routed' : 'standing';
    return {id:g.id, action:state, n:g.men};
  }
  function recap(s) {
    const r = score(s);
    // A group can still be routing on the field when the simulation ends.
    const scattered = r.us.start - r.us.dead - r.held;
    const why = !r.safe ? 'leaderLost' : r.outcome === 'tempo' ? 'timeUp' :
      r.outcome === 'escapou' ? 'passed' : !r.broken ? (s.stats.signalAt === null ? 'noSignal' : 'heldLine') :
      r.held < objective ? 'short' : 'noExit';
    const title = r.success ? (r.extra ? 'great' : 'win') :
      r.outcome === 'retirada' ? 'incomplete' : 'miss';
    return {...r, title, scattered, detail:r.success ? (r.extra ? 'double' : r.us.dead ? 'home' : 'unscathed') : why,
      groups:['lobos','javalis','fundeiros'].map(id=>contribution(find(s,id)))};
  }
  return {record,recap};
}
