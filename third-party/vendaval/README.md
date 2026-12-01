# Créditos dos modelos e da câmera do Vendaval

## Modelos e animações

- **Dragon** e **Dragon Evolved**, de Quaternius, licenciados em [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Páginas dos modelos [Dragon](https://poly.pizza/m/VBvzjFIYws) e [Dragon Evolved](https://poly.pizza/m/LlwD0QNUPj). Os GLBs vieram de [space-ship, commit c53b865c](https://github.com/crisleyhguimaraes/space-ship/tree/c53b865c698d201fae129640f0a14f98f37e081b/public/models). O conversor deriva a geometria, amostra a animação de voo e permite aplicar estilos, cores e partes do Vendaval.
- **Tower square arch**, **Tower square mid windows**, **Tower square roof** e **Rocks large**, do [Castle Kit de Kenney](https://kenney.nl/assets/castle-kit), em CC0 1.0. **Cliff blockcave rock**, do [Nature Kit de Kenney](https://kenney.nl/assets/nature-kit), em CC0 1.0. Os GLBs vieram de [tge-assets, commit e5bd31ec](https://github.com/Hidencod/tge-assets/tree/e5bd31ec8b339b25d66dd5816a21dd517bd1ae87/packs). O conversor usa a cor da textura em cada triângulo. A disposição na pista é original do Vendaval.

## Código reaproveitado

- **Spring**, de James Onnen (Quenty), [NevermoreEngine, commit 9ca2d2eb](https://github.com/Quenty/NevermoreEngine/blob/9ca2d2eb00e4f6358a5aea7192979b7e053ca587/src/spring/src/Shared/Spring.lua). O módulo original é usado para suavizar a câmera de perseguição. [Licença MIT](SPRING-LICENSE.txt).
- **glTF Transform**, de Don McCurdy e contribuidores, MIT. **meshoptimizer**, de Arseny Kapoulkine, MIT. **pngjs**, de Luke Moody e contribuidores, MIT. São dependências de desenvolvimento fixadas em `package-lock.json` e usadas na conversão dos GLB.

Os modelos são inseridos a partir de dados embutidos no place. Em uma experiência publicada, a renderização avançada requer o suporte a Mesh/Image APIs do Roblox. O jogo pode mostrar a geometria básica quando o cliente não consegue criar a malha. A conversão e o teste local não enviam assets para o Roblox. [Requisitos de EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).
