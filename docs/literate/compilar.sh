#!/bin/zsh
# Compila el documento literate de v0.3 con XeLaTeX.
#
#   docs/literate/compilar.sh
#
# 1. Saca del código los fragmentos marcados con `// lp> nombre` … `// lp< nombre`
#    (ver fragmentos.swift) a build/fragmentos/.
# 2. Corre XeLaTeX dos veces: la primera escribe las referencias (páginas
#    del glosario, índice), la segunda las usa.
# 3. Deja el PDF junto a este script. El PDF y build/ no se commitean.
set -euo pipefail

aqui=${0:A:h}
raiz=${aqui:h:h}
cd "$aqui"

swift fragmentos.swift build/fragmentos "$raiz/ReverspectiveLab" "$raiz/Tests"

for pasada in 1 2; do
    if ! xelatex -interaction=nonstopmode -halt-on-error -output-directory=build \
            reverspective-v0.3.tex > build/xelatex.log 2>&1; then
        echo "XeLaTeX falló en la pasada $pasada. Últimas líneas del log:"
        tail -30 build/xelatex.log
        exit 1
    fi
done

cp build/reverspective-v0.3.pdf .
echo "Listo: $aqui/reverspective-v0.3.pdf"
