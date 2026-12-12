# Migrar os modelos aprovados de D:/SENTINEL para o sentinel-assets

Fazer no computador pessoal. Dura poucos minutos. O script **copia** ficheiros existentes, mas só aqueles cujo SHA-256 coincide com o dos manifestos públicos. Não reconstrói, não converte e não substitui nada.

## O que vai ser migrado

São 32 ficheiros listados em [`data/d-drive-migration-plan.json`](data/d-drive-migration-plan.json), gerado a partir de quatro manifestos:

- `data/roman-light-v1.1-battle-manifest.json`: o vélite e as dependências do Roman Heavy V2;
- o manifesto de batalha do M4.2E.3, lido de `origin/feature/tribola-m42e3-natural-posture`;
- `data/equipment-manifest.json`: o equipamento ROM-EQ e LUS-EQ.

O conteúdo:

- **Roman Heavy V2:** `roman_heavy_v2_smooth_grip.glb`, `heavy_v2s_m22_anims.res`, `attachment-profiles.json`.
- **Roman Light V1.1:** o GLB e as 3 texturas.
- **Lusitanian Light M4.2E.3:** os GLB com e sem morphs, as 3 texturas e a biblioteca `posture_v6.res`.
- **Equipamento:** ROM-EQ-001 a 005 e LUS-EQ-001 a 004, com as texturas soltas dos lusitanos.

Os mapas embutidos nos GLB não são copiados à parte: viajam dentro do próprio GLB. Cada ficheiro chega ao destino com o caminho que tem em `character_integration/local/`, dentro de `sentinel-assets/tribola_local/`.

## Passos (Windows, PowerShell, com Git LFS instalado)

```powershell
# 1. O repositório privado (já clonado no PC? então: git -C <pasta> pull)
git clone https://github.com/AntonioSCosta/sentinel-assets.git C:\SENTINEL\sentinel-assets

# 2. Este repositório na branch do standard
git -C <Sentinel> fetch origin architecture/character-integration-standard
git -C <Sentinel> switch architecture/character-integration-standard
cd <Sentinel>\experiments\godot-tribola\character_integration

# 3. Ensaio: não escreve nada e mostra o que copiaria, o que falta e os conflitos
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets C:\SENTINEL\sentinel-assets

#    Se o handoff M3.4B estiver em D:, junte a sua lista de hashes:
#    ... --roster D:\SENTINEL\<pasta>\SENTINEL-M3.4B-HANDOFF\SHA256SUMS

# 4. Cópia verificada
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets C:\SENTINEL\sentinel-assets --apply

# 5. Publicar no repositório privado (o script imprime estes comandos; não os executa)
cd C:\SENTINEL\sentinel-assets
git lfs track "*.res"          # só se o script o pedir
git add .gitattributes tribola_local
git commit -m "Add approved Tribola character assets from the PC (private)"
git push origin main
```

## Como ler o resultado

| Saída | Significado | O que fazer |
|---|---|---|
| `copied` ou `would copy` | o ficheiro foi encontrado em D: com o hash certo | nada |
| `present` | já estava no sentinel-assets com o hash certo | nada |
| `missing` | não há em D: nenhum ficheiro com esse nome e esse hash | procurar noutro disco ou noutra pasta e repetir com outro `--source`; **não** reconstruir |
| `conflicts` | o sentinel-assets já tem um ficheiro diferente nesse caminho | o script não toca em nada; comparar à mão |

Códigos de saída: 0 está tudo presente, 2 faltam ficheiros, 3 há conflitos.

O registo `tribola_local/MIGRATION-MANIFEST.json` guarda, para cada ficheiro copiado, o caminho, o SHA-256, a origem relativa a `D:\SENTINEL` e o manifesto que o lista.

## Depois

Na cloud, um próximo passo pode alargar o `restore_assets.py` para repor `tribola_local/` em `character_integration/local/`. Assim a validação dos três personagens aprovados deixa de depender do PC. Fica por fazer até a migração estar publicada.

Testes do script, sem dados reais: `python -m unittest character_integration/tools/test_migrate_d_drive.py`, a partir de `experiments/godot-tribola` (7/7).
