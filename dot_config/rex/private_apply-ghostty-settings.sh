#!/bin/sh
# Apply the Ghostty look to Rex.app. Run from a Rex tab.
#   sh apply-ghostty-settings.sh            apply settings
#   sh apply-ghostty-settings.sh --themes   also import the VSCode themes (once per Mac)
dir=$(cd "$(dirname "$0")" && pwd)
failed=0

run() {
  if rex do "$@" >/dev/null; then
    echo "ok    $*"
  else
    echo "FAIL  $*"
    failed=$((failed + 1))
  fi
}

# Import first: importing also selects the theme
if [ "$1" = "--themes" ]; then
  for f in "$dir"/themes/*; do
    run client.theme.import "path=$f"
  done
fi

t=client.setting.terminal
i=client.setting.interface

run $i.appearance.scheme value=dark
run client.theme.change "name=Catppuccin Mocha"              # theme
run $t.typography.font "value=JetBrainsMono Nerd Font"       # font-family
run $t.typography.size value=14                              # font-size
run $t.typography.line_height value=20                       # adjust-cell-height = 20%
run $t.advanced_fonts.ligatures value=false                  # font-feature = -liga,-calt,-dlig
run $t.cursor.style value=block                              # cursor-style
run $t.keyboard.option value=sends_alt                       # macos-option-as-alt
run $i.pane_padding.horizontal value=15                      # window-padding-x
run $i.pane_padding.vertical value=15                        # window-padding-y
# Tab bar at the bottom: set by hand (rex do has no "below" value):
#   Settings > Interface > Toolbar > Toolbar layout > Below

echo "$failed failed"
[ "$failed" -eq 0 ]
