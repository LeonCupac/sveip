# Sveip

iPhone-app som lar deg gå gjennom en Apple Music-spilleliste ett kort om gangen. Sveip til høyre for å beholde sangen, til venstre for å fjerne den. Til slutt lager appen en ny, ryddet kopi.

Apple lar ikke apper fjerne sanger fra spillelister de ikke selv har laget. Originalen blir derfor stående til du sletter den i Musikk.

## Bygg
GitHub Actions bygger en usignert `Sveip.ipa` ved hver push til `main` og legger den ut under Releases.

## Installer
1. Legg til kilden `https://github.com/LeonCupac/sveip/releases/latest/download/source.json` i FlareStore, eller last ned `Sveip.ipa` fra Releases.
2. Signer og installer.
3. Gi appen tilgang til Apple Music når den spør.
