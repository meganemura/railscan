# railscan

railscan は、起動した Rails アプリのモデルを読み、すべてのカラムとすべての関連に名前のついた RBS を書き出します。
その RBS があれば、ふつうの Steep が、カラム名の打ち間違い、関連名の打ち間違い、型の違う値、別のテーブルの id をエラーにします。
`railscan check` は Steep を動かし、そのエラーをモデルの言葉で言い直します。

## はじめかた

railscan はまだ RubyGems にありません。
アプリの Gemfile からチェックアウトを指します。

```ruby
group :development do
  gem "railscan", path: "../railscan", require: false
end
```

railscan の RBS は [gem_rbs_collection](https://github.com/ruby/gem_rbs_collection) の Rails の RBS の上に立ちます。
最初に一度、`bundle exec rbs collection init` と `bundle exec rbs collection install` で入れます。
次に、`sig/railscan` を読むターゲットを Steepfile に書きます。

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app"
end
```

RBS を書き出します。
railscan は子プロセスでアプリを起動し、モデルを読み、モデルごとにファイルを一つ書きます。

```
$ bundle exec railscan rbs
wrote sig/railscan/application_record.rbs
wrote sig/railscan/comment.rbs
wrote sig/railscan/coupon.rbs
wrote sig/railscan/customer.rbs
wrote sig/railscan/gift_coupon.rbs
wrote sig/railscan/line_item.rbs
wrote sig/railscan/order.rbs
```

アプリを検査します。
クエリの中のカラム名の打ち間違いはエラーになり、モデルが実際に持つ名前が添えられます。

```ruby
Order.where(customer: @customer, staus: %w[paid shipped])
```

```
$ bundle exec railscan check
app/services/checkout.rb:17:37: [error] Order has no column staus. Did you mean status? (columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)
1 diagnostic
```

この例のアプリは `test/fixture/shop` にあります。

## コマンド

どのコマンドもアプリのルートで動かします。

- `railscan facts [--json]` はアプリを起動してモデルを読み、`.railscan/facts.json` に書きます。
  `--json` を付けると画面にも出します。
  アプリが起動しないときは、アプリ自身のエラーと、そのことを言う一行を出し、1 で終わります。
- `railscan rbs` は facts から `sig/railscan/` を書きます。
  アプリを読み直すのは、facts を書いたあとに入力が変わったときだけです。
  入力は `db/schema.rb` か `db/structure.sql`、`app/models/**/*.rb`、`config/railscan.rb`、`Gemfile.lock` です。
  `sig/railscan/` は railscan のものです。
  もうどのモデルからも出てこないファイルは消し、二回目は何も書きません。
- `railscan check [--json] [--frozen] [PATH ...]` は facts と RBS を最新にしてから、アプリの Steepfile で同じプロセスの中で型検査をします。
  エラーと警告を一つずつ `path:line:column: [severity] message` の形で出し、最後に数を stderr に出します。
  一つも無ければ 0、あれば 1 で終わります。
  パスを渡すと、そのファイルだけを検査します。
  - `--json` は一つの診断を一つのオブジェクトで出します。
    `path`、`line`、`column`、`severity`、`id`、`message` を持ち、言い直した診断は `model`、`kind`(`missing_column`、`missing_association`、`wrong_type` のどれか)、`name`、`suggestion` も持ちます。
  - `--frozen` は CI のためのものです。
    アプリを起動しません。
    コミットされた `.railscan/facts.json` と `sig/railscan/` を読み、どちらかが古ければ、そのファイル名を出して 2 で終わります。
    両方をコミットしておきます。
- `railscan untyped [--json]` は、railscan が untyped のまま残したもの、その理由、アプリでできることを並べます。

## railscan が言い直すもの

`railscan check` が診断を言い直すのは、Steep がクエリのメソッド(`where`、`find_by`、`order`、`pluck`、`includes`、`update!`、`create!` ほか、`lib/railscan/registry.rb` にあるもの)の呼び出しを拒み、その理由を facts で説明できるときです。

```
app/services/checkout.rb:17:37: [error] Order has no column staus. Did you mean status? (columns: ...)
app/services/checkout.rb:22:38: [error] LineItem.order_id takes Order::Id, Integer, or String, not Customer::Id.
```

一つ目は、モデルが持たないカラムや関連の名前と、いちばん近い名前を言います。
二つ目は、カラムが受け取らない型の値を言います。
ほかの診断は Steep が書いたとおりに出します。
受け手は、Steep の型でモデル、そのリレーション、その関連のプロキシでなければなりません。
型の付いていない値への呼び出しは検査されません。

## 決まりごと

**読む型と書く型。**
属性には型が二つあります。
読んだときに返る型と、代入やクエリの条件が受け取る型です。
enum はラベルを文字列で読み、シンボルでも受け取ります。
時刻は `ActiveSupport::TimeWithZone` で読み、`Time` も受け取ります。
decimal は `BigDecimal` で読み、`Integer` も受け取ります。
クエリの条件は、カラムが受け取るものに加えて、nil、その配列、その範囲も受け取ります。

**保存されたレコード。**
読み取りの型は、保存済みのレコードを前提にします。
主キーは値があるものとして読み、`NOT NULL` のカラムは nil でないものとして読み、必須の `belongs_to` は nil でなくそのレコードとして読みます。

**独自の型。**
アプリが定義した属性の型クラスは、`config/railscan.rb` が Ruby の型を宣言するまで untyped です。
クラスか RBS の型の文字列、またはその配列を渡します。
一つの型クラスを多くのカラムで使うときは、ブロックが型オブジェクトを受け取ります。

```ruby
# config/railscan.rb
Railscan.attribute_type "TypedId::Type" do |type|
  { reads: type.id_class, writes: [type.id_class, Integer, String] }
end
Railscan.attribute_type "Money::Type", reads: Money, writes: [Money, Integer]
```

そのクラス自体(ここでは `TypedId` と `Money`)の RBS は、アプリの他のクラスと同じく、アプリが用意します。

**untyped のまま残るもの。**
型は正確か `untyped` かのどちらかで、近いだけの型は書きません。
`railscan untyped` は、次のものを理由付きで並べます。

- JSON やシリアライズしたカラム。
  形が宣言されていないからです。
- railscan の知らない属性の型。
  アプリ自身の型やアダプタの型がそうで、`config/railscan.rb` で宣言するまで untyped です。
- カラムの無い属性。
  仮想の `attribute` がそうです。
- ストアのキーと、Active Storage の添付。
  そのメソッドは `untyped` を受け取って返す形で書きます。
- ポリモーフィックな関連と、railscan が読まないモデルへの関連。
  抽象クラス、テーブルの無いモデル、Active Storage の添付のように `app/models` の外にあるモデルがそうです。
- 複合主キーと、主キーの無いテーブル。
- railscan が enum のオプションを読む前に読み込まれたモデルの enum。
  イニシャライザから読み込んだときがそうです。
- `first name` のように、RBS がキーワードとして書けない名前のカラム。
  条件と代入のキーワードから外します。

次のものも、作りとして untyped にしています。
`build_x` と `create_x` の属性、スコープの引数、関連やテーブルにかける入れ子の条件、生の SQL、`group`、`sum`、`average` の結果、二つ以上のカラムの `pluck`、enum の対応表の値です。

railscan は `app/models` の下のモデルを読みます。
抽象クラスと、テーブルの無いモデルは飛ばします。

## しくみ

`railscan facts` は、アプリ自身のバンドルで、`bin/rails runner` を通してアプリの中で `lib/railscan/reflect.rb` を動かします。
ほかはすべて、それが書いた JSON を読むだけで、アプリを起動しません。
`lib/railscan/signatures.rb` が facts を RBS にし、Steep に触れるのは `lib/railscan/project.rb` だけです。

## 動く環境

Ruby 3.3 以上と Steep 2.1 で動きます。
Rails 8.1.4.1 と SQLite で試しています。
