#!/bin/bash
# Installs Omarchy_Hotkeys into a throwaway HOME against stand-ins for the Omarchy
# and Hyprland commands it uses, then checks adding / replacing / turning off /
# removing hotkeys, the generated Lua, and the manual in three languages.
#   OMARCHY_SRC=/path/to/omarchy bash tests/cli_test.sh   (manual chapters come from there)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${OMARCHY_SRC:-/root/work/ref/omarchy}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" XDG_STATE_HOME="$T/home/.local/state" XDG_DATA_HOME="$T/home/.local/share" OMARCHY_PATH="$T/omarchy"
mkdir -p "$HOME" "$T/bin" "$OMARCHY_PATH/manual" "$OMARCHY_PATH/default/i18n"
if [[ -r $SRC/manual/hotkeys.md ]]; then
  for l in zh-CN ja; do [[ -d $SRC/manual/$l ]] && mkdir -p "$OMARCHY_PATH/manual/$l" && cp "$SRC/manual/$l"/*hotkeys*.md "$OMARCHY_PATH/manual/$l/"; done
  cp "$SRC/manual"/*hotkeys*.md "$OMARCHY_PATH/manual/"
else
  mkdir -p "$OMARCHY_PATH/manual/zh-CN" "$OMARCHY_PATH/manual/ja"
  printf '# Hotkeys\n\nPlanes: Super + Shift.\n' >"$OMARCHY_PATH/manual/hotkeys.md"
  printf '# 快捷键\n\n平面：Super + Shift。\n' >"$OMARCHY_PATH/manual/zh-CN/hotkeys.md"
  printf '# ショートカット\n\nキー：Super + Shift。\n' >"$OMARCHY_PATH/manual/ja/hotkeys.md"
fi
cat >"$OMARCHY_PATH/default/i18n/locales.json" <<'JSON'
{"en":{"site":"https://omarchy.org/"},"zh-CN":{"site":"https://zh.omarchy.org/"},"ja":{"site":"https://omarchy.jp/"}}
JSON
fails=0
S="$T/st"
mkdir -p "$S"
echo zh-CN >"$S/lang"

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
stub omarchy-language "case \${1:-} in locale) echo C ;; *) cat $S/lang ;; esac"
stub omarchy-menu-keybindings 'printf "%s\n" "SUPER + SPACE        → Omarchy 菜单" "SUPER SHIFT + RETURN → 浏览器" "SUPER SHIFT + B      → 浏览器" "SUPER CTRL + A       → 音频" "SUPER CTRL ALT + T   → 显示时间" "SUPER + W / SUPER + Q → 关闭窗口" "SUPER + ~            → 切换 Quake 控制台" "SUPER + LEFT MOUSE BUTTON → 移动窗口" "SUPER ALT + BRACKETLEFT → 缩小摄像头浮层" "ALT + Alt_R          → 开始听写" "SHIFT ALT + L        → Copy URL from Web App"'
stub hyprctl 'case $1 in eval) echo "$2" >"'"$S"'/eval.lua"; [[ -f "'"$S"'/rec-ok" ]] || { echo "no lua"; exit 1; } ;; dispatch) echo "$2" >>"'"$S"'/dispatch.log" ;; binds) echo "[{\"modmask\":65,\"key\":\"B\",\"description\":\"浏览器\",\"dispatcher\":\"exec\",\"arg\":\"\"},{\"modmask\":65,\"key\":\"RETURN\",\"description\":\"浏览器\",\"dispatcher\":\"exec\",\"arg\":\"\"},{\"modmask\":64,\"key\":\"W\",\"description\":\"关闭窗口\",\"dispatcher\":\"killactive\",\"arg\":\"\"},{\"modmask\":64,\"key\":\"\",\"keycode\":10,\"description\":\"Switch to workspace 1\",\"dispatcher\":\"workspace\",\"arg\":\"1\"},{\"modmask\":64,\"key\":\"\",\"keycode\":49,\"description\":\"Toggle Quake console\",\"dispatcher\":\"togglespecialworkspace\",\"arg\":\"qconsole\"},{\"modmask\":72,\"key\":\"\",\"keycode\":34,\"description\":\"Make webcam overlay smaller\",\"dispatcher\":\"exec\",\"arg\":\"\"},{\"modmask\":64,\"key\":\"mouse:272\",\"description\":\"移动窗口\",\"dispatcher\":\"movewindow\",\"arg\":\"\"},{\"modmask\":8,\"key\":\"Alt_R\",\"description\":\"开始听写\",\"dispatcher\":\"exec\",\"arg\":\"\"}]" ;; esac'
stub omarchy-restart-hyprctl "echo reload >>$S/reloads"
stub omarchy-notification-send "true"
stub omarchy-launch-browser "echo \"\$1\" >$S/opened"
export PATH="$T/bin:$PATH"

ok() { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
H="$HOME/.local/bin/omarchy-hotkeys"
LUA="$XDG_STATE_HOME/omarchy/toggles/hypr/zz-omarchy-hotkeys.lua"
CONF="$HOME/.config/omarchy-hotkeys/hotkeys.conf"
# Debian/Ubuntu ship luac5.4, Arch ships plain luac. With neither, Lua checks are skipped.
LUAC="$(command -v luac5.4 || command -v luac || true)"
lua_ok() { [[ -z $LUAC ]] || "$LUAC" -p "$LUA"; }

echo "install"
bash "$ROOT/install.sh" >"$T/install.log" 2>&1 || { bad "install failed"; cat "$T/install.log"; }
check "command linked" "[[ -x $H ]]"
check "two launcher apps, pointing at the program" "grep -q '^Exec=$HOME/.local/share/omarchy-hotkeys-app/bin/omarchy-hotkeys manual' $XDG_DATA_HOME/applications/omarchy-hotkeys-manual.desktop && grep -q 'Name\[zh_CN\]=自定义快捷键' $XDG_DATA_HOME/applications/omarchy-hotkeys-custom.desktop"
check "launcher apps use the project icon" "grep -q '^Icon=$HOME/.local/share/omarchy-hotkeys-app/assets/icon.svg' $XDG_DATA_HOME/applications/omarchy-hotkeys-manual.desktop && [[ -f $HOME/.local/share/omarchy-hotkeys-app/assets/icon.svg ]]"
check "Hyprland file written and reloaded" "[[ -f $LUA ]] && grep -q reload $S/reloads"
check "install message in Chinese" "grep -q '快捷键工具已安装' $T/install.log"

echo "add / replace"
$H add "super+alt + t" "打开终端" "ghostty" >"$T/o" 2>&1
check "chord normalised, line saved" "grep -q '^SUPER + ALT + T | 打开终端 | ghostty$' $CONF"
check "Lua rebind written" "grep -q 'o.rebind(\"SUPER + ALT + T\", \"打开终端\", \"ghostty\")' $LUA && lua_ok"
check "message in Chinese" "grep -q '已设定快捷键 SUPER + ALT + T' $T/o"
$H add "SUPER + SHIFT + B" "火狐" "firefox" >"$T/o" 2>&1; rc=$?; export rc # read inside the check string
check "conflict refused without --force" "(( rc != 0 )) && grep -q '已经用于「浏览器」' $T/o && ! grep -q firefox $CONF"
$H add "SUPER + SHIFT + B" "火狐" "firefox" --force >"$T/o" 2>&1
check "--force replaces, says what it replaced" "grep -q 'SUPER + SHIFT + B | 火狐 | firefox' $CONF && grep -q '替换了「浏览器」' $T/o"
$H add "SUPER + ALT + T" "终端二" "foot" >/dev/null 2>&1
check "re-adding the same chord updates it, no duplicate" "(( \$(grep -c '^SUPER + ALT + T' $CONF) == 1 )) && grep -q '终端二 | foot' $CONF"
$H add "SUPER + ALT + Q" 'say "hi" \ back' 'notify-send "a\\b"' >/dev/null 2>&1
check "quotes and backslashes stay valid Lua" "lua_ok && grep -q 'SUPER + ALT + Q' $LUA"

echo "omarchy 4.6 chords & keycodes"
$H add "SUPER SHIFT + RETURN" "火狐终端" "firefox" >"$T/o" 2>&1; rc=$?; export rc
check "Omarchy 4.6 space-separated modifiers conflict detected" "(( rc != 0 )) && grep -q '已经用于「浏览器」' $T/o"
$H add "SUPER SHIFT + RETURN" "火狐终端" "firefox" --force >"$T/o" 2>&1
check "Omarchy 4.6 space-separated modifiers normalized in conf and Lua" "grep -q '^SUPER + SHIFT + RETURN | 火狐终端 | firefox$' $CONF && grep -q 'o.rebind(\"SUPER + SHIFT + RETURN\"' $LUA && lua_ok"
$H remove "SUPER + SHIFT + RETURN" >/dev/null
$H add "SUPER + comma" "逗号测试" "true" >/dev/null 2>&1
check "comma keysym stays lowercase for xkbcommon" "grep -q 'o.rebind(\"SUPER + comma\"' $LUA && lua_ok"
$H remove "SUPER + comma" >/dev/null
$H add "SUPER + 1" "覆盖工作区1" "true" >"$T/o" 2>&1; rc=$?; export rc
check "keycode-bound workspace 1 conflict detected" "(( rc != 0 )) && grep -q 'Switch to workspace 1' $T/o"
$H add "SUPER + 1" "覆盖工作区1" "true" --force >/dev/null 2>&1
check "replacing workspace 1 also unbinds code:10" "grep -q 'hl.unbind(\"SUPER + code:10\")' $LUA && grep -q 'o.rebind(\"SUPER + 1\"' $LUA && lua_ok"
$H remove "SUPER + 1" >/dev/null
$H add "SUPER + ALT + bracketleft" "覆盖摄像头缩小" "true" >"$T/o" 2>&1; rc=$?; export rc
check "keycode-bound bracketleft (code:34) conflict detected" "(( rc != 0 )) && grep -q 'Make webcam overlay smaller' $T/o"
$H disable "SUPER + ~" >/dev/null 2>&1
check "tilde alias normalizes to code:49 and unbinds both code:49 and grave" "grep -q '^SUPER + code:49 | disable$' $CONF && grep -q 'hl.unbind(\"SUPER + code:49\")' $LUA && grep -q 'hl.unbind(\"SUPER + grave\")' $LUA && lua_ok"
$H disable "SUPER + LEFT MOUSE BUTTON" >/dev/null 2>&1
check "mouse button display alias normalizes to mouse:272" "grep -q '^SUPER + mouse:272 | disable$' $CONF && grep -q 'hl.unbind(\"SUPER + mouse:272\")' $LUA && lua_ok"
$H disable "ALT + Alt_R" >/dev/null 2>&1
check "Alt_R case preserved for xkbcommon" "grep -q '^ALT + Alt_R | disable$' $CONF && grep -q 'hl.unbind(\"ALT + Alt_R\")' $LUA && lua_ok"
$H remove "ALT + Alt_R" >/dev/null
$H add "SHIFT + ALT + L" "复制" "true" >"$T/o" 2>&1; rc=$?; export rc
check "web-app shortcut Hyprland does not hold still counts as taken" "(( rc != 0 )) && grep -q 'Copy URL from Web App' $T/o && ! grep -q 'SHIFT + ALT + L' $CONF"
$H disable "SHIFT ALT + L" >"$T/o" 2>&1; rc=$?; export rc
check "web-app shortcut cannot be turned off, nothing written" "(( rc != 0 )) && grep -q '由应用自己处理' $T/o && ! grep -q 'SHIFT + ALT + L' $CONF"
check "free_keys excludes keycode-bound workspace 1" "$H free 'SUPER' 64 >$T/free46; ! grep -qx 1 $T/free46 && grep -qx 2 $T/free46"

echo "bad input"
$H add "SUPER + ALT" "x" "y" >/dev/null 2>&1; check "chord without a key refused" "! grep -q '^SUPER + ALT |' $CONF"
$H add 'SUPER + $(rm)' "x" "y" >/dev/null 2>&1; check "shell characters in chord refused" "! grep -qF '\$(rm' $CONF"
$H add "SUPER + ALT + Y" "a|b" "y" >/dev/null 2>&1; check "| in description refused" "! grep -q 'ALT + Y' $CONF"
$H add "SUPER + ALT + Y" "x" "" >/dev/null 2>&1; check "empty command refused" "! grep -q 'ALT + Y' $CONF"

echo "disable / remove"
$H disable "SUPER + W" >"$T/o" 2>&1
check "turn off a default" "grep -q '^SUPER + W | disable$' $CONF && grep -q 'hl.unbind(\"SUPER + W\")' $LUA && lua_ok"
$H remove "SUPER + W" >"$T/o" 2>&1
check "removing a turn-off restores the default" "! grep -q 'SUPER + W' $CONF && ! grep -q 'SUPER + W' $LUA && grep -q '已恢复为 Omarchy 默认' $T/o"
$H remove "SUPER + ALT + Q" >/dev/null
check "remove a custom hotkey" "! grep -q 'ALT + Q' $CONF $LUA"
$H remove "SUPER + ALT + Z" >"$T/o" 2>&1; check "removing an unknown chord says so" "grep -q '没有 SUPER + ALT + Z' $T/o"
check "list" "$H list >$T/list; grep -q 'SUPER + ALT + T .*终端二  →  foot' $T/list"

echo "manual"
$H disable "SUPER + W" >/dev/null 2>&1
$H manual >/dev/null
sleep 0.5
M="$XDG_DATA_HOME/omarchy-hotkeys/manual-zh-CN.html"
check "zh-CN manual written and opened" "[[ -f $M ]] && grep -q 'manual-zh-CN.html' $S/opened"
check "Chinese title and placeholders all filled" "grep -q '<title>Omarchy 快捷键说明书</title>' $M && ! grep -qE '@[A-Z_]+@' $M"
data() { sed -n 's#.*<script type=\"application/json\" id=\"data\">\(.*\)</script>.*#\1#p' "$1" | sed 's#<\\/#</#g'; }
check "data block is valid JSON with 11 live hotkeys" "[[ \$(data $M | jq '.all | length') == 11 ]]"
check "custom hotkeys in the manual, turned-off one marked (with / chord match)" "data $M | jq -e '[.custom[] | select(.keys == \"SUPER + W\" and .off and .action == \"关闭窗口\")] | length == 1' >/dev/null"
check "disabled code:49 and mouse:272 match ~ and LEFT MOUSE BUTTON in manual" "data $M | jq -e '([.custom[] | select(.keys == \"SUPER + code:49\" and .off and .action == \"切换 Quake 控制台\")] | length == 1) and ([.custom[] | select(.keys == \"SUPER + mouse:272\" and .off and .action == \"移动窗口\")] | length == 1)' >/dev/null"
$H remove "SUPER + code:49" >/dev/null; $H remove "SUPER + mouse:272" >/dev/null
check "Chinese descriptions kept whole" "data $M | jq -e '[.all[] | select(.keys == \"SUPER + SPACE\" and .action == \"Omarchy 菜单\")] | length == 1' >/dev/null"
check "official chapter in Chinese" "[[ \$(data $M | jq -r .official) == *平面* ]]"
check "officialUrl uses locales.json site for zh-CN" "[[ \$(data $M | jq -r .officialUrl) == 'https://zh.omarchy.org/manual/' ]]"
if command -v node >/dev/null || [[ -x /opt/node22/bin/node ]]; then
  N="$(command -v node || echo /opt/node22/bin/node)"
  sed -n '/^<script>$/,/^<\/script>$/p' "$M" | sed '1d;$d' >"$T/page.js"
  check "page script parses" "$N --check $T/page.js"
fi
echo en >"$S/lang"; $H manual --no-open >/dev/null
check "English manual" "grep -q '<title>Omarchy Hotkeys</title>' $XDG_DATA_HOME/omarchy-hotkeys/manual-en.html"
echo ja >"$S/lang"; $H manual --no-open >/dev/null
J="$XDG_DATA_HOME/omarchy-hotkeys/manual-ja.html"
check "Japanese: our words fall back to English, Omarchy's chapter is Japanese" "grep -q '<title>Omarchy Hotkeys</title>' $J && data $J | jq -r .official >$T/ja; grep -q 'ショートカット\|キー' $T/ja"
echo zh-CN >"$S/lang"; rm -rf "$OMARCHY_PATH/manual"; $H manual --no-open >/dev/null
check "Omarchy 4.6 without local manual keeps official=null and valid officialUrl" "data $M | jq -e '.official == null and .officialUrl == \"https://zh.omarchy.org/manual/\"' >/dev/null"
if command -v node >/dev/null || [[ -x /opt/node22/bin/node ]]; then
  N="$(command -v node || echo /opt/node22/bin/node)"
  check "manual JS groups Omarchy 4.6 space-separated modifiers into planes" "$N -e '
    const fs = require(\"fs\");
    const html = fs.readFileSync(process.argv[1], \"utf8\");
    const js = html.match(/<script>\\n([\\s\\S]*)\\n<\\/script>/)[1];
    const dataText = html.match(/<script type=\"application\\/json\" id=\"data\">([\\s\\S]*?)<\\/script>/)[1];
    const els = { data: { textContent: dataText } };
    const makeEl = (id) => els[id] || (els[id] = { innerHTML: \"\", addEventListener: () => {} });
    global.document = { getElementById: (id) => makeEl(id), querySelectorAll: () => [] };
    eval(js);
    if (!els.allBody.innerHTML.includes(\"Super + Shift：打开应用\")) throw new Error(\"missing superShift plane\");
    if (!els.allBody.innerHTML.includes(\"<kbd>Super</kbd> + <kbd>Shift</kbd> + <kbd>Return</kbd>\")) throw new Error(\"bad kbd split\");
    if (!els.allBody.innerHTML.includes(\"<kbd>Alt</kbd> + <kbd>Alt_R</kbd>\")) throw new Error(\"Alt_R casing lost\");
    if (!els.officialBody.innerHTML.includes(\"https://zh.omarchy.org/manual/\")) throw new Error(\"missing officialUrl link\");
  ' $M"
fi
echo zh-TW >"$S/lang"; $H list >/dev/null; $H remove "SUPER + ALT + Z" >"$T/o" 2>&1
check "Traditional Chinese messages" "grep -q '你的自訂快捷鍵裡沒有' $T/o"

echo "doctor / test"
echo zh-CN >"$S/lang"
$H add "SUPER + ALT + M" "不存在" "no-such-program-xyz --flag" >"$T/o" 2>&1
check "add warns when the command is missing" "grep -q '找不到命令「no-such-program-xyz」' $T/o"
mkdir -p "$OMARCHY_PATH/default/hypr"; touch "$OMARCHY_PATH/default/hypr/toggles.lua"
$H doctor >"$T/doc" 2>&1
check "doctor: Lua config and file found" "grep -q '✓ Omarchy 会读取自定义快捷键文件' $T/doc && grep -q '✓ 自定义快捷键文件' $T/doc"
check "doctor: flags a hotkey Hyprland does not have" "grep -q '✗ SUPER + ALT + M 没有在 Hyprland 中生效' $T/doc"
check "doctor: flags the missing command" "grep -q '✗ 找不到命令：no-such-program-xyz' $T/doc"
check "doctor: replaced browser hotkey seen as active" "grep -q 'SUPER + SHIFT + B 已在 Hyprland 中生效' $T/doc"
rm -f "$OMARCHY_PATH/default/hypr/toggles.lua"; $H doctor >"$T/doc" 2>&1
check "doctor: old Omarchy without Lua config is reported" "grep -q '✗ 这个 Omarchy 版本不读取' $T/doc"
$H add "SUPER + ALT + E" "回显" "echo hotkey-test-ok" --force >/dev/null 2>&1
$H test "SUPER + ALT + E" >"$T/o" 2>&1
check "test runs the command and shows its output" "grep -q 'hotkey-test-ok' $T/o"
$H remove "SUPER + ALT + M" >/dev/null; $H remove "SUPER + ALT + E" >/dev/null

echo "wizard"
# gum stand-in: each call takes the next scripted answer; confirm answers y/n.
stub gum "if [[ \$1 == style ]]; then echo \"\${@: -1}\"; exit 0; fi; a=\$(head -1 $S/gum); sed -i 1d $S/gum; echo \"\$1 \$a\" >>$S/gum.log; printf '%s\\n' \"\$*\" >>$S/gum.args; if [[ \$1 == confirm ]]; then [[ \$a == y ]]; else [[ \$a == CANCEL ]] && exit 1; printf '%s\\n' \"\$a\"; fi"
mkdir -p "$XDG_DATA_HOME/applications"
printf '[Desktop Entry]\nType=Application\nName=Text Editor\nName[zh_CN]=文本编辑器\nExec=edit\n' >"$XDG_DATA_HOME/applications/org.example.Editor.desktop"
printf '[Desktop Entry]\nType=Application\nName=Hidden thing\nNoDisplay=true\n' >"$XDG_DATA_HOME/applications/hidden.desktop"
printf '%s\n' "打开一个应用" "文本编辑器" "Super + Shift：打开应用 · 推荐" "E" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: app picked by its Chinese name, free key, saved" "grep -q \"^SUPER + SHIFT + E | 文本编辑器 | uwsm-app -- 'org.example.Editor.desktop'\$\" $CONF && grep -q '设好了！按 SUPER + SHIFT + E 试试' $T/o"
check "wizard: hidden apps not offered" "$H apps >$T/apps 2>/dev/null; ! grep -q 'Hidden thing' $T/apps && grep -q '文本编辑器' $T/apps"
check "wizard: B is taken by the browser, so not offered" "$H free 'SUPER + SHIFT' 65 >$T/free; ! grep -qx B $T/free && grep -qx C $T/free"
printf '%s\n' "打开一个网页" "youtube.com/feed" "Super + Ctrl + Alt：快捷操作" "Y" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: web page, https added, host as label" "grep -q \"^SUPER + CTRL + ALT + Y | youtube.com | omarchy-launch-webapp 'https://youtube.com/feed'\$\" $CONF"
# SUPER + V hint, and a web address already on the clipboard is filled in.
stub wl-paste "cat $S/clip 2>/dev/null"
printf '%s' "https://news.example.com/today" >"$S/clip"; : >"$S/gum.args"
printf '%s\n' "打开一个网页" "https://news.example.com/today" "Super + Ctrl + Alt：快捷操作" "N" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: clipboard web address filled in, SUPER + V hint shown" "grep -q -- '--value https://news.example.com/today' $S/gum.args && grep -q 'SUPER + V 粘贴网址' $S/gum.args && grep -q \"omarchy-launch-webapp 'https://news.example.com/today'\" $CONF"
printf '%s' "echo hi; rm -rf ~" >"$S/clip"; : >"$S/gum.args"
printf '%s\n' "打开一个网页" "CANCEL" >"$S/gum"
$H wizard >/dev/null 2>&1
check "wizard: clipboard that is not a web address is not filled in" "grep -q -- '--value  --width' $S/gum.args && ! grep -q 'rm -rf' $S/gum.args"
rm -f "$S/clip" "$T/bin/wl-paste"
# Open a terminal (Foot) and run a command in it; the terminal stays open.
stub foot 'exec "$@"'
stub uwsm-app '[[ $1 == -- ]] && shift; exec "$@"'
stub xdg-terminal-exec 'exec "$@"'
stub agy "echo \"agy \$*\" >$S/agy.ran"
stub say "printf '%s\n' \"\$*\" >$S/say.ran"
# The saved command starts a login shell, which resets PATH from the profile: put the stubs there.
run_saved() {
  local line; line="$(grep -F "| $1 |" "$CONF" | sed 's/^[^|]*| [^|]*| //')"
  printf 'export PATH=%q:$PATH\n' "$T/bin" >"$HOME/.bash_profile"
  bash -c "$line" </dev/null >/dev/null 2>&1
  rm -f "$HOME/.bash_profile"
}
: >"$S/gum.args"
printf '%s\n' "打开终端并运行命令" "foot" "agy --dangerously-skip-permissions" "终端：agy" "Super + Ctrl + Alt：快捷操作" "G" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: terminal command saved as Foot running it in a login shell that stays open" "grep -qF \"| 终端：agy | uwsm-app -- foot bash -lc 'agy --dangerously-skip-permissions; exec bash'\" $CONF"
check "wizard: only installed terminals offered, default first" "grep -q 'Omarchy 默认终端 foot' $S/gum.args && ! grep -q alacritty $S/gum.args"
rm -f "$S/agy.ran"; run_saved "终端：agy"
check "wizard: the saved terminal command really runs the program" "grep -qx 'agy --dangerously-skip-permissions' $S/agy.ran"
printf '%s\n' "打开终端并运行命令" "Omarchy 默认终端" "say \"it's ok\"" "说句话" "Super + Ctrl + Alt：快捷操作" "H" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
rm -f "$S/say.ran"; run_saved "说句话"
check "wizard: default terminal works and quotes in the command survive" "grep -q 'xdg-terminal-exec bash -lc' $CONF && grep -qx \"it's ok\" $S/say.ran"
check "wizard file still valid Lua with terminal commands" "lua_ok"
# Enter on an empty command box asks again (it used to fail: the grey example text looked filled in).
printf '%s\n' "打开终端并运行命令" "foot" "" "echo one | upper" "管道" "Super + Ctrl + Alt：快捷操作 · 推荐" "P" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: empty command asks again instead of failing" "grep -q '还没填命令' $T/o && grep -q '| 管道 |' $CONF"
check "wizard: terminal commands recommend Super + Ctrl + Alt" "grep -q 'Super + Ctrl + Alt：快捷操作 · 推荐' $S/gum.args"
stub upper "tr a-z A-Z >$S/upper.ran"
rm -f "$S/upper.ran"; run_saved "管道"
check "commands with a shell pipe are kept intact and run" "grep -qF \"bash -lc 'echo one | upper; exec bash'\" $CONF && grep -qx 'ONE' $S/upper.ran"
$H add "SUPER + CTRL + ALT + J" "管道2" "dmesg | tail -n 5" >/dev/null 2>&1
check "add: command with a pipe accepted, spaces around | kept in the Lua" "grep -qF '\"dmesg | tail -n 5\"' $LUA"
check "add: a | in the label is still refused" "! $H add 'SUPER + CTRL + ALT + K' 'a | b' 'true' >/dev/null 2>&1"
$H doctor >"$T/doc" 2>&1
check "doctor looks at the program inside the terminal command" "grep -q '找到命令：agy' $T/doc"
$H remove "SUPER + CTRL + ALT + P" >/dev/null; $H remove "SUPER + CTRL + ALT + J" >/dev/null
$H remove "SUPER + CTRL + ALT + G" >/dev/null; $H remove "SUPER + CTRL + ALT + H" >/dev/null
rm -f "$T/bin/foot" "$T/bin/uwsm-app" "$T/bin/xdg-terminal-exec" "$T/bin/agy" "$T/bin/say" "$T/bin/upper"
printf '%s\n' "打开一个网页" "not a url" >"$S/gum"
$H wizard >"$T/o" 2>&1
check "wizard: bad web address refused" "grep -q '不像网址' $T/o && ! grep -q 'not a url' $CONF"
printf '%s\n' "打开一个应用" "文本编辑器" "Super + Shift：打开应用 · 推荐" "F" "取消" >"$S/gum"
$H wizard >/dev/null 2>&1
check "wizard: saying no at the end saves nothing" "! grep -q '^SUPER + SHIFT + F |' $CONF"
check "wizard file still valid Lua" "lua_ok"
$H remove "SUPER + SHIFT + E" >/dev/null; $H remove "SUPER + CTRL + ALT + Y" >/dev/null

echo "record keys"
touch "$S/rec-ok"
(sleep 1; $H captured "super + f1") &
printf '%s\n' "打开一个网页" "example.com" "保存" >"$S/gum"
$H wizard >"$T/o" 2>&1; wait
check "pressing SUPER + F1 records it and Save stores it" "grep -q \"^SUPER + F1 | example.com | omarchy-launch-webapp 'https://example.com'\$\" $CONF && grep -q '你按的是：SUPER + F1' $T/o"
check "recording mode is left and Hyprland reloaded" "grep -q 'hl.dsp.submap(\"reset\")' $S/dispatch.log"
check "recording Lua is valid and enters the submap" "{ [[ -z \$LUAC ]] || \"\$LUAC\" -p $S/eval.lua; } && grep -q 'hl.dispatch(hl.dsp.submap(\"omarchy-hotkeys-record\"))' $S/eval.lua && grep -q 'code:\" .. shift_punct' $S/eval.lua"
(sleep 1; $H captured "SUPER + SHIFT + B") &
printf '%s\n' "打开一个网页" "example.org" "取消" >"$S/gum"
$H wizard >"$T/o" 2>&1; wait
check "a taken combination says what it does now; Cancel saves nothing" "grep -q '它现在用于「浏览器」，保存后会替换' $T/o && ! grep -q example.org $CONF"
(sleep 1; $H captured cancel) &
printf '%s\n' "打开一个网页" "example.net" "取消" >"$S/gum"
$H wizard >"$T/o" 2>&1; wait
check "Esc while recording cancels" "grep -q '已取消' $T/o && ! grep -q example.net $CONF"
check "settings window: floating and solid" "grep -q 'o.window(\"org.omarchy.hotkeys\", { opacity = \"1 1\" })' $LUA && lua_ok"
rm -f "$S/rec-ok"; $H remove "SUPER + F1" >/dev/null

echo "uninstall"
echo zh-CN >"$S/lang"
$H uninstall >/dev/null
check "program, link, apps, Hyprland file removed" "[[ ! -e $HOME/.local/share/omarchy-hotkeys-app && ! -e $H && ! -e $LUA && ! -e $XDG_DATA_HOME/applications/omarchy-hotkeys-manual.desktop ]]"
check "your hotkeys file kept for a reinstall" "grep -q 'SUPER + ALT + T' $CONF"
bash "$ROOT/install.sh" >/dev/null 2>&1
check "reinstall brings your hotkeys back" "grep -q 'SUPER + ALT + T' $LUA"

echo
if ((fails)); then echo "$fails 项失败 failed"; exit 1; fi
echo "全部通过 all passed"
