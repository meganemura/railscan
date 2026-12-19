# 12/18 ② 位置引数と状態依存の伝播

保存WB b54a88c7。181→184はconfig_results.md。184から bash verification/inference/research/replay_memo.sh tmp/fresh190 で台帳一致。標準Rails 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7 の activesupport/lib/active_support/delegation.rb を tmp/delegation188.rb に保存（SHA256 e3fa82eb32a5036010954e5ed915cf74490d9118bea78e36a7a8a56d5cc054db）。生成メソッドの直接呼出しとインスタンスへの直接呼出しの違いを合成例で再現。未検証の条件付き結果。

|段階|導出/943|戻/引|完/部/無|結果増|Scarp秒|RSS KiB|
|---|---:|---|---|---:|---|---|
|184|496|403/93|302/122/189|0|2.89→2.18|521092→521164|
|185 f6f9a6ee|499|403/96|302/124/187|0|2.72→1.88|519072→521160|
|187 9aaa65bc→513aea1e|500|404/96|303/124/186|5|3.13→1.87|519700→519832|
|189 89217f17|502|405/97|304/124/185|1|2.79→2.18|520436→520984|
|190 cb26851a|505|408/97|305/126/182|10|2.72→2.03|519824→519880|

181→190で489→505 (53.55%)、テスト補助9とアプリ7。両器145ファイル4004位置結果+18、呼出先のみ+9 (present? 8、destroy! 1)。片側1維持。各採用段階で既型退行0、診断追加0、Steepの未宣言ivarとFallbackAny各1解消。既報nil診断保持。内部未型3。④固定重複303、文字一致258、要確認45。公式・誤報・誤変更・改名未測。

- 185 文字列定数、直前代入、配列eachとsplat、非NULL列を持つ保存済みfixture読出しを合流。fixtureの差替・未保存・未知の書込では撤回。serve_metadata_documentのURL引数はString、残余キーワードは保留。
- 186でリレーション委譲とモデル契約の一致からキャッシュを導出。501、結果+13だが認証状態と再読の相関がなく130行admin?に両器診断+1。187は直接検索結果を台帳保留、ivarと合流後のAccessToken | ApiToken | nilを投影。PROJECT_MEMO=1で診断を再検査可能。未知の再代入、動的委譲変更で撤回。
- 188はCurrentの全読出しで8行userに両器診断+1。初版は委譲setter戻り値の混同もあった。189で修正し代入式を使うクラス側はSession、instance session=(Session)→User?。リセットは格納値をクリア、クラス読出しはSession?。super後の相関が必要なinstance読出しは保留。PROJECT_INSTANCE_READER=1で再検査。resetフック・外部書込・method_missing経由なら再計算。
- 190 正規表現キャプチャは不一致を残しString?、通常の単一PKとモデルまたはnilの比較はbool。独自比較・変換では保留。次に状態ガードの根拠と再読安定性を分離する。
