# M8-4 1f0c526b

## 条件付き導出
55fd45e3から#40の製品3ファイルをGitHub blobで照合。既存9行を再検査し整数メモ、部分的な帰還値、ループ依存引数を追加。345行中反例関連22、有限観測208、未了115。追加行の実適用数不明。0c069f36回答待ち。

- 428 c764c211。直接のwhile経由8件は保留、末尾整数とmemo整数対照は維持。一方 Array#each/reverse_each のbreakが未反映。合成CLIでは直接・局所・ivar代入・private引数経由の7戻り値でArray対nilまたは文字列。break.patchは原因の切り分け用。誤型を保留しnextと内側block・whileの対照3例は維持するが、新たな正しい型の導出は0。M8.Results.partialExitはbreakの捕捉先と値が未解決なら撤回。M8.Parameters.loopは転送経路不明なら撤回。M8.Results.integerMemoは未知の旧値で撤回。
- ①v11は手渡しSHAを取得できず、公開済みPR #43の3d1584e2で検査。AR8.1.4.1 SQLiteの22例は許可10件すべてRelation、WhereChain 5件を保留。Relation 7件も保留。where.not、missing、associatedの直接・order経由を含む。標準dispatchと引数変換が条件。13試験125検査、Shop boot 2件skip。1239 70011ffe。
- H10はpd二分割のsha256検査後、55fd45e3に製品・試験だけ適用。既存1/29と追加4/105。通常のArray#eachとfreeze、hostと定数の閉包が崩れれば撤回。1530 13dbcce1。
- ①フラグは55fd45e3のflagsで静的再生。LB 264d5897 285ファイルとWB 45422f2 202ファイルのapp/lib/test/spec配下。末尾respond_to 28/15。実際の構文木を用い宣言元だけMimeRespondsと仮定し他の呼出型を供給しない合成Scarp入力で、off→onはLB0/WB4件のnil。残り28/11件は呼出情報が必要。TEST_SELFは空の起動情報、shipped契約でwritten_variablesを比較。候補消失LB1/WB0、該当する裸のprocessはLBの1ファイル6呼出。M8.test.selfはselfがテスト以外なら撤回。M8.FormatArmsは宣言元・結果型未確認なら撤回。実生成の誤型0判定は保留、1528 6854c4bb。
- ⑤のC12b・H16/17とW1追加の本体は未取得。既定有効化は承認していない。

## Leanモデル内証明
Block.leanで既存Body.Exitを使用。中間の転送呼出はbreakを通過させ発生元が捕捉、nextはblock帰還。eachは標準Array・全反復同じ結果の限定モデル。escape、carried、normalNext、firstBreak、bareMiss。追加axiomなし、escape以外はpropext依存。origin.rbでMRI6例。

## 原文から生成RBS
Prismとモデルの対応、Scarpの実出力と全経路の健全性は未証明。break.rbはplainの実生成反例。

## 製品統合
⑥は0。展開後 source /workspace/.devtools/activate、bash gate/check.sh。静的再生は bash gate/static.sh で固定公開アーカイブ取得、SHA照合後にRubyファイルを静的解析。対象アプリ自体は実行しない。旧世代のスクリプトは別展開で実行。
