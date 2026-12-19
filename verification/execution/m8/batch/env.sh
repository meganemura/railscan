dest=/workspace/.devtools/scarp032
if ! test -d "$dest/gems/scarp-0.3.2-x86_64-linux-gnu";then
 file=$(mktemp --suffix=.gem)
 curl -fsSL https://rubygems.org/gems/scarp-0.3.2-x86_64-linux-gnu.gem -o "$file"
 echo "ea592b5e07c44d9e23cd7a29074d0a41802e8cbe667ffc5c945271eab195072e  $file" | sha256sum -c -
 gem install --local "$file" --install-dir "$dest" --ignore-dependencies --no-document
fi
export RUBYLIB="$dest/gems/scarp-0.3.2-x86_64-linux-gnu/lib:$RUBYLIB"
