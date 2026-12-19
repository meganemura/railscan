# M8 差分監査

研究枝 3cad51fd、main d7084628。前回の本体は report.md、今回は next/report.md と next/HEAD が基準。前回3fe088edに next.patch を git apply。合成実験は展開先で source /workspace/.devtools/activate 後、bash next/check.sh。最初の台帳の再作成用 run.sh は旧版専用。

## 条件付き導出
#24 の間接呼出2形は保留に変わり通常の引数なし送信は維持。#25 の再代入8検査・継承2検査。更新は next/changed.tsv の10行。関係するソースの行番号も更新した。335行のうち29行は反例関連、189行は観測のみ、117行は個別試験未了。LB/WBは以前の保存表の文脈件数。規則の実適用数は未取得。next/peer.tsv の15分類は⑦の報告で、当地の実行数に含めない。

H10は外側のclass_evalにより字句上のownerと実行時の対象がずれる。H11はtapブロックへの別名引渡しを追えていない。next/shadow/probe.rb と next/flow/probe.rb が実生成まで再現。M8.HOST は解決先変更で撤回、M8.ALIAS は同一性不明の書込時に撤回。H12はDecision #64 により88e815d5版を採用し、core-onlyを撤回。実行したのはSteep。判定別の範囲は next/verdicts.tsv。

## Lean モデル内証明
Effects.transfer、shadowMiss、tapLast、tapPreserves。後者は元の要素型が保たれることと、同じ配列なら追加値も型を満たすことの同値。追加公理なし、標準依存 propext と Quot.sound。

## 原文から生成RBSまで
未証明。Prismとモデルの対応、呼出先網羅、外部署名の正しさ、生成器への接続は仮定。H10/H11の照合は有限の反例。

## 製品統合
0件。公式測定、公開、mainへの書込なし。

## 追補

#26 は Object 混入、外部署名読取、署名変更によるキャッシュ失効の3行を追加。署名の主体または内容が変われば該当導出を再検査する。next/Rows.lean が今回の共通義務。

#29 の修正後は直接の class_eval を拒否したが、定数別名経由で bool が残る。H11d は tap の反例を拒否したが、itself を介すると nil が残る。next/fixed29 と next/fixed11 の probe.rb が修正確認、variant.rb が残存反例。H6 は直接の上書きを検出。Instrumentation に内部helperを加えると変更を観測しても契約が残る。next/h6module.rb は契約撤回判定と実Railsの有限照合。Effects.ownerAlone と checkedLookup は owner と selector の組の照合を扱う。M8.HOST は同一ownerでもselectorが異なれば撤回。

試験運用では1524のshowが3連続でTransport closedとなり、wait呼出0回で通常運用に復帰。

## 最新判定

#30 のマージ後も merged.rb で同一moduleへの追加時に誤許可、merged_class.rb で直接上書きの撤回を再確認した。#29 と H11 は再修正済み。final29 と final11 の2組の合成CLIで既報4反例に対する誤型を撤回した。H12-writeは複合代入の保留を含め2試験7検査が通過した。個別実行ログは write.log、final29.log、final11.log。過去の判定と最新の判定は verdicts.tsv の下の行を優先する。
