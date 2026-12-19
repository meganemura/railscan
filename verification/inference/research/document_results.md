# 12/18 ② 保存入力の条件付き導出

WB 45422f2d、boot b54a88c7、標準Rails 439aad5a。公式・統合・改名に不使用。943は戻り613と引数330。ivar等は別分母で今回未測。未観測を除外しない。実装は研究枝だけ。

|段階|導出|戻/引|完/部/無|内部未型|両器結果増|Scarp秒|RSS KiB|
|---|---:|---|---|---:|---:|---|---|
|boot|202|202/0|130/72/411|7|—|—|—|
|164 edf7c6c2|467|388/79|283/126/204|4|—|—|—|
|166 ef1da7f4|469|389/80|285/125/203|4|4|2.58→2.33|516296→516188|
|167 efdaff80|473|390/83|288/123/202|3|22|3.18→1.98|518700→519232|
|168 b12e9dc7|474|391/83|289/123/201|3|1|3.03→2.22|518336→518304|
|169 47b12a3f|475|392/83|290/123/200|3|0|2.82→2.29|519436→519444|
|170 a4810b4b|477|394/83|291/124/198|3|1|2.67→1.92|518688→520280|
|171 3bd31688 + 根拠連結|479|394/85|293/122/198|3|1|2.63→2.17|520760→519228|

164→171 49.52→50.80%。145ファイル、共通4004、片側1保持。結果+29、parseとkeysの既型具体化2、診断増減0。既報の空配列nil診断は保持。Steep解析失敗0。時間は単発で順序効果あり。精度・誤報・誤変更・安全改名の公式確認は未実施。残因は外部入口、未解決dispatch、動的書込等で内訳は未集計。

- Surfguard 0.2.0 lib/surfguard.rb SHA256 3a325c923742c0835e9de2572b73ebb91363a5fdfc9a3934f648f9a453894ca3。凍結配列と非空検査から public_addresses は Array[String]、download_from の引数は String。165 TRY_EXHAUSTION=1 で同期each成功時return、最後の失敗時raiseからdownloadもString候補。空なら反例。470だが94行BlockBodyTypeMismatch +1、結果+5変更1、2.72→1.97秒515776→515652。投影保留し根拠保存。
- 標準JSON、キー文字列、検査後変更なし。parse Hash[untyped, untyped]→Hash[String, document_value]。fetch は { name: String?, redirect_uris: document_value }。任意JSONを文字列配列と仮定しない。
- refresh_metadata_document は暗黙nil・重複救済を含む self | ::Oauth::Client | nil。boot単一適用先のみでresolveは ::Oauth::Client?。metadata_fresh? は正常時bool、nil受信の例外は保持。
- resolve と url? の引数は untyped→::request_value。通常params、アプリ入口3、転送1、監査済テスト17（定数・文字列・文字列列挙・ヘルパー）、別dispatch1。外部・反射・テンプレート等の追加入口なしが条件。根なし循環不採用、未知入力は依存先まで撤回。テスト監査は指定したファイル版と対象の組限定。ソース集合・公理・boot・適用先・解析位置が変われば再生成。
- 保存入力で bash verification/inference/research/replay_document.sh tmp/fresh171。前段の各alignは call_alignment.rb へ同一段のcheckerディレクトリ、new.json、pairNc-after.json、出力を指定。根拠はflow171c.json、位置別はwb_slots.tsv。次にコンストラクタ全入口とivar読出しを結ぶ。

## 追試 172–173

2cf7aa7f で両器の uid:String と _Unsaved#uid:String? を合流。Money? 反例と同様、初期化済みでも属性値にnilが残り得る。追加書込と未保存側の欠落は保留。単一割当と通常の生成経路、外部生成・別名・反射・継承先追加なしを前提に変更で撤回。

    ruby verification/inference/constructor_field_test.rb
    ruby verification/inference/constructor_field.rb tmp/wb1522 tmp/wbc171c/sig/sigfactory tmp/flow171c.json tmp/align171.json oauth/client_metadata_document tmp/field173

PROJECT_READER=1 の172は481/943、結果+3変更1。url:String? で130–131行のURI引数とlengthに両器+2。Scarp 2.74→2.06秒517736→517748KiB。投影保留。173 は initialize(String?) と @url:String? のみ。480/943 (50.90%) 戻394引86 完293部123無197 内部3。ivar1は別計。共通4004結果差0。両器追加0、Steepの39行UnknownInstanceVariableのみ宣言により解消。2.83→1.88秒519560→519696KiB。次に全refresh入口が文字列ガード後または定数指定で構築したレコードか検証し、呼出文脈だけを具体化する。

## 174–175 正常出口による絞り込みと時間の算術

bash verification/inference/research/replay_fields.sh tmp/fresh175 で171保存入力から台帳cmp一致。先行する生成元の全辺と _Unsaved の前提を残した。172の診断2件を避ける目的で型を決めず、正常終了の根拠を独立に検査した。

- be258239。生成より前のヘルパーが同じ属性を Digest::SHA256.hexdigest に渡す。nilならTypeErrorを実行確認。標準処理と同一値の再読出しが条件。書換え、別属性、短絡、救済、to_s経由なら撤回。キャッシュ処理中の外部書換えは未証明。条件内で initialize(String)、@url:String、url→String。481/943 戻395引86 完294部123無196。両器結果+5、診断変更0。Scarp 2.63→2.07秒522296→522052KiB。
- 32ff4d90。tmp/duration175.rb は rails/rails 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7 の activesupport/lib/active_support/duration.rb。SHA256は生成器で照合。8.1.4.1の補助ライブラリとこのファイルを -I と -r で読み duration_flow_test.rb を実行。1秒と5秒で2秒上限のminはDurationとFloatの両方を再現。標準coerceとtap、動的追加書込なし。未初期化nilは減算で例外。remaining_time→Duration、timeouts→open_timeoutだけDuration | Float、他3キーDuration。483/943 (51.22%) 戻397引86 完296部123無194、内部3。両器結果+3、診断変更0。Scarp 2.67→1.86秒518584→518564KiB。④固定表と281重複、文字一致237、要確認44。公式未測。次は複数入口に跨るガードとブール式。
