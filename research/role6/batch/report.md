# M8-4 397a1404

## 条件付き導出
1f0c526bから#43・#44。GitHubの製品差分6ファイルをblob照合。既存12行とScarpのhash入力・局所2行。347行、反例関連22、有限観測210、個別未了115。LB/WB実適用数は未確定。公式測定なし。

* #43 scope 22例でRelationと判定した10例は実値と一致。WhereChain 5例とRelation 7例は保留。13試験125検査、Shop boot 2件skip。
* #44 旧conditional反例はSteepで保留、Scarp 0.3.2でInteger対String。後続書込は両系保留。428 0081cc1d。M8.Scarp.hashLocalは分岐のどれかが未確認なら撤回。hash.patch は当該三項式の診断用で、整数対照は維持。一般の入れ子条件式・別名を保証しない。
* B228 は④eaa29458→②86547645で順次apply --check成功。両版でproject.rbs再生成一致。各checkerで30→40検査、旧7戻り値とprivate引数の誤型撤回。入れ子の内側呼出が末尾なら外側まで保留。通常dispatch・書込の網羅が崩れれば撤回。1530 b867789f参照。
* H16+17は1f0ebe3bからcd70db9。⑤報告のcollectionなしLB/WBで追加0、誤型追加0。collectionあり22/4は⑦の報告、⑥は全行未検査。固定原文285/202ファイルのto_param候補11/0、perform候補16/1、Outline.aliases抽出0/0。H16は全overloadの上限が必要。43試験126検査とalias 2試験2検査成功。H17は2ファイルの同名aliasを逆順にloadし実値1、両checkerでoff保留からon String。428 d198938e。M8.Aliasはコピー元の競合で撤回。alias.patchで競合例は両系保留。動的再定義は別途要検査。既定有効化は保留。

## Leanモデル内証明
Snapshot.merge は二つの候補集合の全結果条件、conflict は文字列単独の反例、recovered は既存Body.Mapへの書込直後の読出し。追加axiomなし。前二者はpropext、最後はpropext、Classical.choice、Quot.soundに依存。

## 原文から生成RBS
aliasとhashで実生成の反例あり。Prism対応、読込順、Scarpの完全性は未証明。

## 製品統合
⑥は0。展開後 source /workspace/.devtools/activate、bash batch/apply.sh、bash batch/check.sh。静的集計はbash gate/static.sh後、batchでruby -Ion/lib screen.rb。旧世代の台帳再生成は別展開先で実施。
