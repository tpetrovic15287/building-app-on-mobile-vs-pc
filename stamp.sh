#!/bin/sh
# Run after changing anything in klub/, klub-stari/, novi-dizajn/ or fotoklub/ and before committing. It puts a fingerprint of each file in its
# address, so phones never mix a new page with old saved files.
cd "$(dirname "$0")/klub" || exit 1
stamp() {
  for f in "$@"; do
    v=$(sha256sum "$f" | cut -c1-8)
    sed -i -E "s#\"$f(\\?v=[0-9a-f]+)?\"#\"$f?v=$v\"#" index.html
  done
  grep -oE '[a-z]+\.(css|js)\?v=[0-9a-f]+' index.html
}
stamp style.css config.js app.js
cd ../klub-stari || exit 1
stamp style.css config.js app.js
cd ../novi-dizajn || exit 1
stamp style.css mock.js app.js
cd ../fotoklub || exit 1
stamp style.css mock.js app.js
