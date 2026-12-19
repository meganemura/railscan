# M8-4 差分監査 fd6a6982

## 条件付き導出
d7084628 から #32、#33、#31、#21（検証のみ）、#35 を確認。changed.tsv は再監査21行と既定無効の末尾リテラル1行。全336行中、反例関連19、観測のみ201、未了116。反例関連は独立した不具合数を表さない。判定履歴は verdicts.tsv と ../next/verdicts.tsv。

* #32 SQLite の rollback 6例と #33 の同一モジュール helper 再定義を再検査。#35 は肯定5、否定16。
* M8.HOST は owner と名前の一致が前提。M8.ENTRY は通常帰還しうる上書きを網羅できない時点で停止判定を撤回。define_method("fail") で正常帰還すると @label/read が Integer に対して実値 nil。render/head にも影響。literal-names.patch は研究用で動的定義全般は未解決。
* M8.ALLOC は初期化を通らない経路があれば非nil保証を撤回。H14 の allocate、H14b の public_method(:allocate).call で String 対 nil。83f89f15 で後者も nil を含む。外部呼出・動的名前構築は未保証。文字列データだけでも撤回しうる。
* #36 は合成 gem で異種混合4例の型保留と全整数対照を検査。Shop fixture 不在で project_results_test は未検証。
* exposure.tsv は app 以下のファイル数、直接 allocate、停止名リテラル候補、plain モードの変数総数、確定数。LB 125、WB 109 ファイルで候補は各0。main 32/204、10/43。combined 31/204、7/43。実適用数・前提違反数は未確定。0c069f36 回答待ち。

## Lean モデル内証明
Initial.exactBound は初期化済み値が型内なら未初期化経路許可時の nil 包含が必要十分。mustNotReturn は候補網羅を仮定、missed は空の名前表の限界。追加 axiom なし。missed のみ propext に依存。Rows は共通義務で各実装の証明ではない。

## 原文から生成 RBS
Prism と意味規則の対応、名前収集の完全性、原文から生成までの健全性は未証明。CLI 照合は有限例。

## 製品統合
⑥による統合、公開、公式測定は0。

## 再現
展開先で source /workspace/.devtools/activate 後 bash audit/check.sh。旧世代のスクリプトは旧台帳を再生成するので別展開先で実行。アプリ入力は同梱しない。
