# 12/18 ② コントローラ全書込と部分テンプレート

WB保存入力 b54a88c7。190→195はstate_results.md。195から bash verification/inference/research/replay_partials.sh tmp/fresh198 で台帳cmp一致。④9e03a6c8を参照し、宣言複写の加算を避け、診断の位置・番号差を別記。公式・製品・誤変更・改名は未測。

|段階|導出/943|戻/引|完/部/無|結果増|Scarp秒|RSS KiB|
|---|---:|---|---|---:|---|---|
|195|519|422/97|319/123/171|0|3.13→2.13|522468→522440|
|196 f53ac8d1|519|422/97|319/123/171|0|2.77→1.93|522052→521928|
|197 0ff51bd6|526|423/103|320/123/170|5|2.72→2.17|522340→522668|
|198 d35c0448|529|423/106|322/121/170|8|2.67→2.13|523876→524004|

190→198は505→529/943、53.55→56.10%。内部未型3。145ファイル4004共通、結果+26、宣言のみ+3、片側1保持。Scarpの各直前直後は診断増減0、別プロセス間の190→198生差は+5/-5。paired_rendering.rbで全項目を照合し4組が型変数番号、1組がURI union順序。tap結果1も同じ順序差。Steepは未宣言ivar4件解消。④固定重複327、文字一致275、要確認52。別原本に加算しない。

- 196 親クラス・Concern込み各10定義、全4書込。Bookmarksの@leaf: Leaf?、ManifestsとSearchesの@leaves: Leaf::ActiveRecord_Relation?。未代入nil保持、3枠別計。動的書込・別名・継承変更で撤回。
- 197 ERBのbool明示・省略とヘルパー内転送を合流。hotkey_data_attributes(String, ?enabled: bool)→Hash[Symbol,String]?。不明なキーワード展開・入口・再代入を保留。
- 198 set_leafはLeaf | Array[Leaf]のまま。set_leafableで配列にないleafableを正常に呼べた後、部分テンプレート4+4+1経路で引数3件をLeafに限定。継承したコールバック順、通常の描画、動的代入先と入力の非重複、追加呼出なしが条件。
- 199 cf51532e。ruby verification/inference/view_binding_gap.rb tmp/wb1522 tmp/partial198.json tmp/wbbase70/full/facts.json leafables_controller new tmp/gap199.json。newは@leafableへ代入するが3ビューは@page、@picture、@sectionを別々に読む。通常のset_leafable対象にnewはない。外部書込や別描画の有無・実行到達は未確認。nil除外も不具合断定もせず、次はこの入口を保持し正常出口を分離する。
