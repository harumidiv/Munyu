#!/bin/zsh
# 撮影用ビルド（capture.patch を当てた DEBUG ビルド）から、ゲーム画面を実寸で書き出す。
# 使い方: ./capture.sh <Munyu.app> <撮影用シミュレータのUDID> [iphone|ipad|duo]
# シミュレータの「むにゅ」は上書きされ、進行も撮影用に変わる。普段使いの端末は指定しないこと。
set -e
app=$1; u=$2; here=${0:A:h}; mkdir -p $here/raw
xcrun simctl install $u $app
file=$(xcrun simctl get_app_container $u harumidiv.Munyu data)/Documents/shot.png
shoot() { # 機種 幅 高さ 倍率 場面 HUDなし
  rm -f $file
  xcrun simctl terminate $u harumidiv.Munyu 2>/dev/null || true
  xcrun simctl launch $u harumidiv.Munyu -shot $5 -bare $6 -wide $2 -tall $3 -scale $4 -quiet YES -playStairs NO >/dev/null
  for i in {1..40}; do sleep 1; [ -f $file ] && break; done
  sleep 1; cp $file $here/raw/$1_$5$([ $6 = YES ] && echo _bare).png
}
for d in ${=3:-iphone ipad duo}; do
  case $d in iphone) s=(956 440 3);; ipad) s=(1376 1032 2);; duo) s=(951 669 3);; esac
  for x in hero castle story guide foes king ice; do shoot $d $s $x NO; done
  for x in island jelly ice chocolate night; do shoot $d $s $x YES; done
done
xcrun simctl terminate $u harumidiv.Munyu || true
