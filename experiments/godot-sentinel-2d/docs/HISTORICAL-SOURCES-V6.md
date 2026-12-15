# Historical source register — Campaign V0.6

Extends `HISTORICAL-SOURCES-V3.md` (read that first: its caveats still hold) to the 160×104 km world built by
`tools/build_region_v6.py`. This is a game map, not a reconstruction. The region is compressed and stylised: a place
named in the sources sits in its rough direction from the Herminius massif, never at a measured position.

**How the sources were checked.** Web searches on 2026-12-14/15 (search result text, not full readings). Before release a
person should read the cited passages in a published translation. Items marked *unverified* rest on memory.

## Categories

Every site in `region.json` now carries `history.category`, one of four values (text in `strings.json`,
`history.<category>`, shown in the settlement panel):

| Category | Meaning | V3 `era` codes it covers |
|---|---|---|
| `attested` | Named in the ancient sources and the identification is secure | — (new) |
| `disputed` | Named in the ancient sources; where it stood is argued or unknown | `attested_uncertain` |
| `legendary` | Later legend or local tradition; no ancient source | `legendary` |
| `fictional` | Imagined for the campaign; `basis` may note that the *kind* of place is attested | `attested_type`, `fictional` |

`world_rules.places.<id>.era` (the V3 code) is kept unchanged for compatibility; `history.basis` gives the reason in
one sentence. Disputed places are never shown as certain: the panel says "Placed here by conjecture."

## New places (V0.6)

| Place | Kind | Category | Basis |
|---|---|---|---|
| Igaedis | castro | attested | *Civitas Igaeditanorum*, at Idanha-a-Velha. The site is secure, but the name is known only from Roman-era inscriptions (including the Alcântara bridge list, CIL II 760). The town of 147 BC is reconstructed |
| Lancia | castro | disputed | *Lancienses Oppidani* on the Alcântara bridge inscription (CIL II 760, AD 104–106). The seat is argued: Belmonte (Centum Cellas) has been proposed; A. Guerra (*Conimbriga* 46, 2007) argues for a link with the Ocelenses |
| Conistorgis | castro | disputed | Appian, *Iberica* 57–58: the Lusitanians under Caucaenus crossed the Tagus, attacked the Conii (subjects of Rome) and took Conistorgis. Site unknown (Pax Julia and Medellín among proposals). Placed only as "far to the south" |
| Monsanto | refuge | legendary | *Lenda da Bezerra*: after a long siege the defenders fed a calf their last grain and threw it from the walls; the besiegers left. Versions name Romans, Moors or Castilians; no evidence it happened. Celebrated on 3 May (Festa das Cruzes). The granite hill is real |
| Fonte da Moura | sacred | legendary | The enchanted *moura* of springs and rocks is a later Portuguese folk motif. Anachronistic on purpose, labelled as legend |
| Castra Vetera | ruin | fictional | Roman marching camps of the earlier campaigns are attested in general; this one is imagined |
| Cromeleque | sacred | fictional | Stone circles (*cromeleques*) exist in the south and are far older; this one is imagined |
| Castra Ripae | fort | fictional | Imagined Roman camp on the far bank |
| Fráguas, Lameiro, Azinhal, Montado, Seixo, Castro Velho, Queimada, Castro Queimado, Penha Alta, Lapa do Sul | villages, castro, ruins, refuges | fictional | Connecting settlements and landmarks |

Chiefs' names (Caturo, Reburro, Pintamo, Cilio, Malgeino, Apilo, Tureo, Celtio, Bouto) follow the shape of personal
names on Lusitanian-area inscriptions (*Caturo*, *Reburrus*, *Pintamus*, *Celtius*, *Boutius*…). *Unverified* as a list;
they are invented characters, not attested people.

## Reclassified V3 places

| Place | V3 `era` | V0.6 category | Note |
|---|---|---|---|
| Oxthraca | attested_uncertain | disputed | Appian, *Iberica* 58: Marcus Atilius took Oxthracae, "the largest city" of the Lusitanians (c. 152 BC). Site unknown; **the ruin and its layout (Freebuff's scenario) are a speculative reconstruction** |
| Erisana | attested_uncertain | disputed | Appian, *Iberica* 69 (*unverified chapter*) |
| Mons Veneris | attested_uncertain | disputed | Appian, *Iberica* 64 (*unverified chapter*) |
| Berrões, Anta da Moura, Cabeço das Ofertas | attested_type | fictional | The kind of place is real; these are imagined |
| all other V2/V3 sites | fictional | fictional | |

## Left out

- **Moron** (Strabo 3.3.1): Brutus' base on the Tagus in 138 BC, probably near Santarém. After Viriathus' death and
  far downstream of this map; left out rather than moved.
- **Cava de Viriato** (Viseu): a later earthwork that legend ties to Viriathus. It lies north-west of the massif,
  inside the frozen V2/V3 quarter; left out rather than moved.

## References (URLs as found)

- Appian, *Spanish Wars* 56–60: https://www.livius.org/sources/content/appian/appian-the-spanish-wars/appian-the-spanish-wars-12/
- Conquest of Oxthracae: https://en.wikipedia.org/wiki/Conquest_of_Oxthracae
- Conistorgis: https://en.wikipedia.org/wiki/Conistorgis
- Appian on Viriathus (Harland): https://www.philipharland.com/Blog/?p=11493
- Moron: https://en.wikipedia.org/wiki/Moron_(ancient_city)
- Alcântara inscription, CIL II 760: https://heurist.huma-num.fr/heurist/judaism_and_rome/tpl/public-record/252
- Guerra, *Sobre o território e a sede dos Lancienses*: https://ap1.sib.uc.pt/bitstream/10316.2/37750/1/sobre_o_territorio_e_a_sede_dos_lancienses.pdf
- Lancia Oppidana toponym (*CFC*): https://revistas.ucm.es/index.php/CMPL/article/download/53220/48889/100449
- Lenda da Bezerra de Monsanto: https://www.infopedia.pt/artigos/$lenda-da-bezerra-de-monsanto
- Festa das Cruzes: https://lifecooler.com/artigo/atividades/festa-das-cruzes-ou-do-castelo/322139
- Monsanto (Câmara de Idanha-a-Nova): https://www.cm-idanhanova.pt/turismo/aldeias-historicas/monsanto.aspx
