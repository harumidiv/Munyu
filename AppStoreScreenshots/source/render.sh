#!/bin/zsh
# raw/ のゲーム画面に見出しを重ねて、App Store の各枠のサイズに書き出す。
# 使い方: ./render.sh [iphone|ipad|duo]
here=${0:A:h}; cd $here; tmp=$(mktemp -d)
browser="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
for d in ${=1:-iphone ipad duo}; do
  case $d in iphone) w=1434 h=660 k=2 to=iPhone_2868x1320;; ipad) w=1376 h=1032 k=2 to=iPad_2752x2064;; duo) w=951 h=669 k=3 to=iPhoneDuo_2853x2007;; esac
  mkdir -p ../$to
  for n in 01_title 02_jump 03_worlds 04_enemies 05_boss 06_ice 07_castle 08_story; do
    "$browser" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --user-data-dir=$tmp/p \
      --force-device-scale-factor=$k --window-size=$w,$((h+200)) --virtual-time-budget=10000 \
      --screenshot=$tmp/$n.png "file://$here/screenshot.html?w=$w&h=$h&d=$d&n=$n" 2>/dev/null
    swift $here/flatten.swift $tmp/$n.png ../$to/$n.png $((w*k)) $((h*k))
    # 6.3インチは 6.9インチとほぼ同じ縦横比なので縮小でつくる
    if [ $d = iphone ]; then mkdir -p ../iPhone_2622x1206; swift $here/flatten.swift $tmp/$n.png ../iPhone_2622x1206/$n.png 2622 1206 $((w*k)) $((h*k)); fi
  done
done
rm -rf $tmp
