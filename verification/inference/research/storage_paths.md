# 2026-12-18 ② ブロックの出口・タプルと保存先

保存WB 45422f2d、boot b54a88c7、RBS 4.2.0。初期202/943。条件付きのみ、公式・製品・安全改名なし。誤報・誤変更の個別実測なし。研究環境で bash verification/inference/research/replay_storage_paths.sh 新規出力先。replay222a全台帳と保留表cmp成功。前段の215署名、保存両器JSON、同bootが必要。project_boot_slots.rb、view_probe_audit.rb、exit_credit.rb、arm_inventory.rb。Scarp単発の時間とHWM標本、Steep時間RSS未測。

|段階 SHA|導出|戻/引|完全/部分/無|秒|KiB|
|---|---:|---|---|---|---|
|215 367eec92|565|434/131|343/109/161|2.83→1.93|522972→522800|
|217 d53fbc5d fc5a76ea|566|435/131|344/109/160|2.72→1.93|521616→523876|
|218 056dd8aa|568|437/131|346/109/158|2.88→2.48|522648→522572|
|219 af7d3e91 7e09481a|573|442/131|351/109/153|2.98→2.88|521880→522064|
|220 15c404f3|575|444/131|353/109/151|3.05→2.12|522112→522184|
|221 12f05bb3|577|446/131|355/109/149|2.82→2.28|520948→520880|
|222 594b17d1|578|446/132|356/108/149|2.74→2.48|523772→522504|

59.92→61.29%、内部未知3。④固定0335f143と375重複（同文310、review65）、8比較保留。145ファイル共通4004結果生+8、経路欠落3保留、残り+5。fetchの新規宣言は戻りに内部未知があり除外。片側1残す。Scarp診断生±4、Steep±1は全てT番号のみ。既報空配列nil診断維持。過去215の宣言のみ保留4も取消さない。

- ④1accd394と整合。呼出ごとに型変数を分け、宣言の型変数が引数にも現れる場合は単純恒等則から除く。本番 start / request_get / read_body の正常結果は Net::HTTPResponse / Net::HTTPResponse / String。テスト側は34入力、文字列化、フィールド代入、捕捉なしscanとeach、末尾yieldから全てArray[String]。両器の生出力は最外で応答の代わりにNet::HTTP、内側2件でテスト側のみ。公式・改名に使用不可。入口制約の検査と正常時の型は独立。再代入・追加の呼出・非局所脱出・別提供者・書換えで撤回。
- 保存値のキーは定数、直前代入、配列反復、保存済みfixtureの非NULL列。documents: () -> untyped から () -> ::Hash[::String, [::String, ::String]]。外部書込・別名経由変更で撤回。
- 通常のattr_accessor書込メソッドは (untyped) -> untyped から [Value] (Value) -> Value。代入式の戻りを根拠にせず、再定義で撤回。6宣言のうち1件は_Recordのみで加算なし。tapの書込位置と元の生成結果を両器照合し、別所有者を分離して読出4件はString?。未書込・再取得のnil保持。反射や一括代入等で撤回。private引数は閉じたextend selfの5送信でSymbol。
- 次は分岐別の正常帰還と呼出制約の整合を確認し、未導出の根本原因を複数枠単位で再集計する。

### 追試223

tmp/f2f1522から bundle exec ruby ../../verification/inference/effective_slots.rb ../remaining222.json ../wbc222c ../effective223.json。入力は同ディレクトリから bundle exec ruby ../../verification/inference/remaining_slots.rb ../c943/sig_count.rb ../wbbase70/full/facts.json ../wbc222c/sig/sigfactory ../remaining222.json。RBS 4.2.0のDefinitionBuilderに検査と同一の署名・標準ライブラリ集合を供給。直接対応しない39枠の内訳は戻り14、引数25。うち_Record由来13戻りと匿名keyword restの2引数は参照先に型がある。未解決は1戻りと23引数。元カウンタに上乗せしない。定義を複写せず、参照先と位置のハッシュを保持。既存の同名宣言や多重定義、内部untypedがあれば保留。合成例 effective_slots_test.rb は匿名rest・キーワード・継承・内部未知・対応なしを検査。
