# Historical source register — World Expansion V3

What each place in the 80×52 km map stands on, and where the game departs from the record. This is a game map,
not a reconstruction. The whole war is folded into one region of about 80 by 52 km, so places the sources put
hundreds of kilometres apart sit a day or two's march from each other. That compression is deliberate and is noted
below wherever it matters.

**How the sources were checked.** Through web searches on 2026-12-14. livius.org and cts.perseids.org could not be
opened from the build environment: DNS failed, so their pages were not fetched. Citations to them rest on the search
result text and the passage numbers quoted there, not on a full reading of the page. The chapter numbers for
Oxthracae (58) and Galba (59–60) appeared in those results. The numbers for Tribola (63), Venus' mountain (64) and
Erisana (69) do not: they are given from memory and must be checked. Before release, a person should read the cited
Appian passages in a published translation.

## Categories

The brief's four categories, as the game stores them (`world_rules.places.<id>.era`, text in `strings.json`
`era.<era>`, shown on request with the "?" of the action panel):

| Brief | `era` | Meaning in game |
|---|---|---|
| Attested, location uncertain | `attested_uncertain` | Named in ancient sources; where it stood is unknown |
| Attested (type) | `attested_type` | Places of this kind existed here; this one is imagined |
| Legendary | `legendary` | Later legend, no ancient source. **Not used yet**: no place needs it |
| Fictional | `fictional` | Imagined for the campaign |

No V3 place uses the plain "attested, known location" category. The one real site we drew on (Cabeço das Fráguas)
appears under another name, as an imagined place of an attested kind (see below).

## Places

| Place (map name) | Kind | Category | Basis |
|---|---|---|---|
| Oxthraca | ruin | attested_uncertain | Appian, *Iberica* 58: Marcus Atilius took "their largest city, called Oxthracae" (c. 152 BC). Location unknown |
| Erisana | castro | attested_uncertain | Appian, *Iberica* 69: Servilianus besieged Erisana, "one of his [Viriathus'] towns" (c. 142 BC). No modern site identified |
| Mons Veneris | refuge | attested_uncertain | Appian, *Iberica* 64: Viriathus crossed the Tagus to a mountain "covered with olive trees, called Venus' mountain". Not identified |
| Tribola | hidden thicket path | attested_uncertain | Appian, *Iberica* 63: in 147 BC Vetilius followed Viriathus into a thicket near Tribola and died in the ambush. Usually placed far to the south (Barbesula/Guadiaro valley), and uncertain even there |
| Montes Hermínios (the region) | — | attested_uncertain | *Mons Herminius* in the sources on Caesar's campaign of 61–60 BC (Cassius Dio 37.52–55, via a secondary source). Pleiades equates it with Serra da Estrela; P. C. Carvalho calls the location unknown and questioned |
| Vale Ermo | abandoned | fictional | Its text refers to Galba's massacre of 150 BC, which is attested (Appian, *Iberica* 59–60; Viriathus among the few who escaped). The village itself is imagined |
| Cabeço das Ofertas | sacred | attested_type | Modelled on Cabeço das Fráguas (Sabugal), whose Lusitanian rock inscription lists animal offerings (sheep, pig, bull) to local gods. The inscription is from the Roman period and probably later than 147 BC, so the game shows offerings and no inscription. Readings are disputed (Tovar, Untermann; Cardim Ribeiro 2014 reads it as an invocation) |
| Berrões | sacred | attested_type | Granite boars and bulls (*verracos*, *berrões*) of the Vettones and their neighbours, 4th century BC onward, probably marking pastures. Their purpose is debated |
| Anta da Moura | ruin | attested_type | Neolithic dolmens (*antas*) are common in Portugal; this one is imagined. **The name is anachronistic**: "da Moura" comes from much later folklore (the *mouras encantadas*). It is kept as a map label that Portuguese players recognise. Rename it if the anachronism is unwanted. No source search was done on antas; the type is common knowledge, not verified for this map |
| Castra Hiberna | fort | fictional | Roman winter camps (*hiberna*) are attested in Hispania. This camp, and its prisoners, are imagined |
| Cova da Loba, Covão, Fonte, Barca | cave, villages | fictional | Imagined. Their trades (herders, smiths, ferrymen) are ordinary for the region |

The V2 places (Vau, Ribeira, Souto, Penedo, the forts, Mata Escura, Lapa, Penhas Negras) are unchanged and fictional.

**Not used.** Endovelicus (São Miguel da Mota, Alandroal): 80+ votive inscriptions, but Roman-period and far to
the south. It is left out rather than moved.

**No overt supernatural.** Sacred places give morale, fame or local knowledge (a path, food), because people meet
and talk there. None gives powers.

## References (URLs as found)

- Appian, *Iberica* 56–60 (Oxthracae, Galba): https://www.livius.org/sources/content/appian/appian-the-spanish-wars/appian-the-spanish-wars-12/
- Appian, *Iberica* (Perseus/Scaife text, Oxthracae): https://cts.perseids.org/read/greekLit/tlg0551/tlg007/perseus-eng2/10.56-12.67
- Appian, *Iberica* (Erisana): https://cts.perseids.org/read/greekLit/tlg0551/tlg007/perseus-eng2/12.67-12.72
- Appian, *Iberica* 61–65 (Tribola): https://livius.org/sources/content/appian/appian-the-spanish-wars/appian-the-spanish-wars-13
- Appian, *Iberica* 66–70 (Venus' mountain): https://www.livius.org/sources/content/appian/appian-the-spanish-wars/appian-the-spanish-wars-14
- Conquest of Oxthracae: https://en.wikipedia.org/wiki/Conquest_of_Oxthracae
- Battle of Tribola: https://en.wikipedia.org/wiki/Battle_of_Tribola
- Lusitanian Wars: https://en.wikipedia.org/wiki/Lusitanian_Wars
- Viriathus: https://www.worldhistory.org/Viriathus
- Mons Herminius, Pleiades: https://pleiades.stoa.org/places/236480
- Mons Herminius, Carvalho (*Gerión*): https://revistas.ucm.es/index.php/GERI/article/download/105885/4564456577294/4564456796256
- Cabeço das Fráguas (*Conimbriga*): https://impactum-journals.uc.pt/conimbriga/article/view/5059
- Cabeço das Fráguas (MITRA): https://humanidadesdigitales.uc3m.es/s/mitra/item/55953
- Endovelicus (MITRA): https://humanidadesdigitales.uc3m.es/s/mitra/item/63861
- Verracos (*CMPL*): https://revistas.ucm.es/index.php/CMPL/en/article/view/102418
- Verraco: https://en.wikipedia.org/wiki/Verraco
