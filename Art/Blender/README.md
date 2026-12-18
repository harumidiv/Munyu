# むにゅの3Dモデル

編集用の原本はこのフォルダの `.blend` です。Blender 5.3.1 で作成しました。
ゲームは同じ階層の [Munyu/Models](../../Munyu/Models) にある `.usdz` を読み込みます。
Xcode の Copy Bundle Resources には Models フォルダだけを登録しています。

| フォルダ | モデル | Blender での見本 |
| --- | --- | --- |
| Characters | [むにゅとホッピング](Characters/Munyu.blend) | [キャラクター](../../Preview/Models/Cast.png) |
| Enemies | Guard、King、Mochi、Konpeito、Ghost | [敵とボス](../../Preview/Models/Cast.png) |
| Enemies | HoneyBee、SodaCrab、Walrus、LavaDrake、MoonOwl | [各コースの中ボス（上段）](../../Preview/Models/Residents.png) |
| Enemies | Sprout、SodaFish、Penguin、EmberPudding、Comet | [各コースの通常敵（下段）](../../Preview/Models/Residents.png) |
| Collectibles | MunyuBerry、Drop | [むにゅの実](../../Preview/Models/MunyuBerry.png) |
| Environment | Castle、Windmill、Bridge、Tree、Matcha、Gate、Lollipop、Portal | [建物と小物](../../Preview/Models/Village.png) |
| Platforms | Macaron、Pudding、Foam、Jelly、Slime、Wax、WaxCracked | [足場](../../Preview/Models/Platforms.png) |

「むにゅの実」は [props.py の berry()](props.py) に形状を定義しています。初回の書き出しや見本の作成時に `Collectibles/MunyuBerry.blend` がなければ自動で作成します。作成後は他のモデルと同じように編集できます。天空城の「月のしずく」はゲーム側で Drop の色を変え、輪を加えています。

各コースの敵の初期形状は [residents.py](residents.py) で作成します。中ボスの王冠はモデルの一部です。羽・ハサミ・ひれは `ArmL` と `ArmR`、チョコ竜と火のこプリンの炎は `Flame` を支点に [SweetFoe.swift](../../Munyu/Scene/Title/SweetFoe.swift) で動きます。名前と原点を維持してください。

## 形を直してゲームに反映する

1. 変更したい `.blend` をBlenderで開きます。編集モードで部品にカーソルを置き、L キーを押すとつながった部分を選択できます。
2. 編集を保存します。オブジェクトの原点、親の Empty、マテリアル名はアニメーションや色の変更に使います。
3. Mac のターミナルでプロジェクトのルートから次のコマンドを実行します。末尾に対象の名前を拡張子なしで指定します。

```sh
BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
if [ ! -x "$BLENDER" ]; then
  BLENDER="/Volumes/Blender/Blender.app/Contents/MacOS/Blender"
fi
"$BLENDER" --background --factory-startup --python-exit-code 1 --python Art/Blender/build.py -- export Characters/Munyu
```

対象を複数並べるとまとめて書き出せます。全件を書き出す場合は `export` の後ろを省略します。
書き出しには macOS の `/usr/bin/usdcat` と `/usr/bin/usdzip` を使います。更新した原本とUSDZはセットで管理してください。
同じファイル名なら、書き出した後にXcodeでアプリを再ビルドすると反映されます。

## 編集時に維持するもの

- Blender の上方向は +Z、正面は −Y です。書き出し時に SceneKit の +Y 上、+Z 正面に変換します。1 m がゲーム内の1単位です。
- 主人公はゴム足の底が原点です。`Rider` の下に `Head` があり、その下に耳と目の左右の支点があります。バネの自然長は 0.36 です。
- Empty の名前と親子関係は [build.py](build.py) の `PIVOTS`、ゲームから参照するマテリアルは `SLOTS` で確認できます。新しいメッシュは対応する支点か `Root` の下に置きます。
- 書き出しはモディファイア適用後のメッシュと Principled BSDF のベースカラー、粗さ、金属度、アルファの数値を使います。画像テクスチャやアニメーションの自動変換には対応していません。マテリアル名は半角英数字とアンダースコアを使います。
- 足場は中心が原点で、上面の目安は Z = 0.56 です。マテリアル名で表面の種類を選びます。中央にも頂点を残すと押したときになめらかにへこみます。割れるワックスは通常時と割れた後の両方を更新します。
- 読み込みは [ModelLibrary.swift](../../Munyu/Scene/Title/ModelLibrary.swift)、押し込みは [Footing.swift](../../Munyu/Scene/Title/Footing.swift) が担当します。素材の細かな凹凸、ステージごとの配色、島の広さに合わせる地形や飾り、影、演出、当たり判定はSwift側にあります。モデルの外形を大きく変えたときは当たり判定も確認してください。

## プレビューと初期モデルの作成

```sh
"$BLENDER" --background --factory-startup --python-exit-code 1 --python Art/Blender/preview.py
```

Cycles で [Preview/Models](../../Preview/Models) に4枚の見本を出力します。末尾に `-- Residents` を付けると各コースの敵だけを描画できます。ゲーム内の照明、配色、動作とは差があります。

`build.py -- create` は `.blend` が存在しないモデルに限り、初期形状を作成してUSDZも出力します。通常の編集後は `export` を使います。
