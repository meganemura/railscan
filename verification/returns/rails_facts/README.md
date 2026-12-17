# Rails 起動事実からの条件付き RBS

sigfactory-1523 の研究出力。製品の確定型や改名には使わない。
アプリの固定ソース、スキーマ、Gemfile.lock、起動環境のどれかが変われば全出力を再構築する。
モデル固有の Relation / CollectionProxy 宣言は別途必要。構文解析済みでも他の宣言との整合は未検証。

## 再現

F はこのディレクトリの絶対パス、APP はアプリのルート、D は新規の絶対パスの出力先。
対象の固定 bundle でテスト用DBを作成済みの隔離コピーを使う。
起動と読み出しでもアプリのコードが動くので本番接続や外部サービスを無効化する。

```sh
mkdir "$D"
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/snapshot.rb" "$D/boot.json")
ruby "$F/query_test.rb"
ruby "$F/derive.rb" "$APP" "$D/current" "$D/boot.json"
REVOKE=enum,relation_methods ruby "$F/derive.rb" "$APP" "$D/held" "$D/boot.json"
ruby "$F/metrics.rb" "$D/held" "$D/current"
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/check_attributes.rb" "$D/current/ledger.json" "$D/fresh.json")
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/check_boot.rb" "$D/current/ledger.json" "$D/count.json")
```

derive は研究側 Ruby と Prism、ActiveSupport、RBS で実行。末尾に登録型等の事実JSONを追加可能。
check_enums は enums.json、check_store は store.json、check_overrides は ledger.json を入力にする。
check_boot の count は抽出したキーから再構成した空のRelationの検査で、元の呼出経路全体の再現ではない。
ledger は候補ごとの根拠と保留理由を保存する。REVOKE は対応する規則のみに適用する。

## 研究実測 811e92c6

|対象|固定ソース|初期ソースのみ|boot併用|生成候補|集計等の呼出|別枠の自作クラスメソッド|
|---|---|---:|---:|---:|---:|---:|
|CodeTriage|b1041cb9|168|177/178|173/174|4/4|12/15|
|Lobsters|264d5897|526|589/612|559/570|30/42|2/17|
|Writebook|45422f2d|168|185/190|177/181|8/9|0/0|

同一位置で862→951/980。新規92、撤回3、型変更2。集計等にはRuby配列のcountも含む。
未導出は呼出状態13、関連5、列型3、登録3、引数2、所有者・未観測・委譲先が各1。
conditional.rbs の909定義と呼出42件を区別する。別ファイルのData、store、enum、
Concern生成、引数なし自作クラスメソッドは分母外で、既存製品との差分には加算しない。
自作はモデル直下の引数なし def self で完全14、部分0、未導出18。全アプリの網羅率ではない。

DB制約だけで未保存レコードのnilを除かない。validate付きenumは未保存の登録外値があり読み出し保留。
通常のRails API、標準のメソッド探索、非groupの入口、登録どおりの型変換を仮定。
モデルの既定scope、外部書込、上書き、別名の影響には再検証が必要。
grouped count はHash、非grouped count はInteger。未知のグループキーは保留する。

## 研究追補 f3a6f606

固定候補は955/980。CodeTriage 177、Lobsters 592、Writebook 186。
生成909/925は不変。集計等46/55に、privateキーワード引数の配列1、
副問い合わせと外側のgroupを区別した2、Data構築地点でのsize特殊化1を含む。
残る呼出状態9、関連5、列型3、登録3、引数2、所有者・未観測・委譲先各1。
Dataの特殊化は汎用クラスへ逆伝播しない。

### 保存済み生成RBSとの比較

BASE は対象の保存済み full/sig-sigfactory.tar.gz 内の sig/sigfactory ディレクトリ。
D/current は同じアプリで上記手順により生成した出力。変更ファイルだけを別ディレクトリへ出す。
既存署名に対する研究用差分であり、元の実行で型が確定していたことを意味しない。

```sh
ruby "$F/overlay.rb" "$BASE" "$D/current" "$D/comparison"
ruby "$F/generic_overlay.rb" "$BASE" "$D/current" "$D/generics"
```

|保存fullのartifact ID|戻り全体のuntyped置換|Hash要素具体化|書き込みの総称化|
|---|---:|---:|---:|
|CT 17160276812 / 17149224389|各36|0|0|
|LB 17152387650 / 17156741181|各173|各1|各21|

各行の2条件は重複加算しない。CTは引数の異なる委譲2件保留。
別枠でLB Comment::Tokensの読者2と構築2メソッド（位置・キーワードの各2形式）を総称化。
同梱RBSの外で旧型引数のまま参照していないことを仮定する。
いずれもRBS再parse結果。型検査器全体の診断と安全な改名への効果は未検証。

### 登録属性の履歴と書き込み

```sh
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/check_store.rb" "$D/current/store.json" "$D/store-probe.json")
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/check_writers.rb" "$D/current/store_writers.json" "$D/writer-probe.json")
```

LBの22属性で履歴等176メソッド×5状態と、writer22メソッド×7入力を検査。
changes_appliedによる変更確定を用い、実DB保存と区別する。型付きの値が過去にも保持されている前提。
writerは通常のHashAccessorで正常帰還時のみ。入力型とキャスト後の読者型は異なり得る。
REVOKE=prior でrestoreも撤回。REVOKE=store_writer でwriterの総称化を撤回。

## 既存の呼出・診断との突合

研究用の型を採用する前に、既存の型付き呼出・宣言元・診断への影響を調べる。
この比較は app/**/*.rb に限定する。テスト、テンプレート、改名先の意味保存は別に確認する。

```sh
# アプリ内で runner から snapshot.rb を実行後、LBでは同じ環境で以下も採取
(cd "$APP" && RAILS_ENV=test bundle exec ruby bin/rails runner "$F/controller_snapshot.rb" "$D/controllers.json")
ruby "$F/derive.rb" "$APP" "$D/out" "$D/boot.json" "$D/controllers.json"
# sigfactoryのルートで実行。FULLは保存したfull/facts.jsonと
# full/sig-sigfactory.tar.gzを含むfullディレクトリ
bash verification/returns/rails_facts/replay_diagnostics.sh "$APP" "$FULL" "$D/out" "$D/recheck"
```

CTはcontrollers.jsonを省く。研究側Rubyで抽出し、チェックのみリポジトリのbundleを使う。
元のRBSと変更したRBSを独立した一時ディレクトリで調べ、元のファイルには書き込まない。
保存した各実験のlibraries.loadedを復元する。別の環境のライブラリで代用しない。
すべての対象ファイルから呼出結果が取得できなければその回は失敗する。

trialでは引数を含めた研究署名を試し、位置ごとの診断増加、宣言元消失、
既知の具体型の変更と呼出位置の不一致から撤回候補を作る。
直前の呼出に基づく候補は原因を証明しない。行単位と開始桁までの二通りの共通部分を
withdrawn.jsonに保存する。revisedは元の署名から再構築し、両チェッカーを再実行する。
check_comparison.rbは診断リストの完全一致、呼出位置、既存宣言元と具体型の保持を確認する。
条件が成立しない実験結果も残し、回帰を隠す目的で診断や入力を削除しない。
異なる版への持ち越しはWITHDRAWに既存withdrawn.jsonを指定してoverlay.rbを再実行し、
新たな測定に照らして検証する。判定通過は製品での正しさの証明ではない。
