# 3177a7b8 差分監査

## 条件付き導出
fd6a6982 以後の製品差分5ファイルをGitHubのblobと照合。#34 の契約2件、#36 のhashと局所変数追跡2件を追加し関連5行を再検査。340行中反例関連21、有限観測203、未了116。既存の同名契約は別行を維持。旧集計の候補数は実適用数ではない。LB/WB の blank? は54/6候補、present? は73/41候補。receiver が Core の実装に到達しない場合は撤回。SQLite で未保存、保存済み、破棄後の2メソッド6例一致。

M8.Steep.hash は別名を含む全書込と分岐の検査が前提。hash.rb の conditional と other は文字列入力で実値 String に対して実生成 Integer。428 7a48b9f9 へ報告。引数が未確定な分岐や未検査の後続書込で保証撤回。Reassigned 11試験29検査成功。
W2C12 723453a7 は候補版のみ。M8.Scarp.literalExit の一意行とフラグ対応が崩れれば撤回。合成Scarp入力で4経路とも呼出行保留、唯一の肯定例だけdef保留解除。Scarp自体は未起動。

## Lean モデル内証明
HashExit.preserve は全域関数の更新と値域条件の同値、missed は文字列による反例、terminal は正常帰還後の定数写像。追加axiomなし。前2件はpropextに依存。Ruby Hashの実装や解析器の証明には及ばない。

## 原文から生成RBS
Prism、Scarpとの対応と全入力の健全性は未証明。反例2件は実生成を照合。

## 製品統合
⑥は0。展開先で source /workspace/.devtools/activate 後 bash red/check.sh。旧スクリプトは旧台帳を生成するため別展開で実行。
