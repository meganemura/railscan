# What a booted app answers about the app's own defs: whether each is
# still its owner's method, and what a class that inherits it answers in
# its stead. Behind SIGFACTORY_BOOT_DEFS=1, body inference reads these in
# place of the statements that ran at load.
require_relative "test_helper"

class BootDefsTest < Minitest::Test
  FILES = {
    "app/models/shelf_tag.rb" => <<~RUBY,
      class ShelfTag
        def code = 1
        def size = 2
        define_method(:size) { "s" }
        def name = 3
        def weight = 4
        def label = 7
        prepend TagWrap
      end
    RUBY
    "app/models/tag_wrap.rb" => <<~RUBY,
      module TagWrap
        def label = "w"
      end
    RUBY
    "app/models/bin_tag.rb" => <<~RUBY
      class BinTag < ShelfTag
        attr_reader :name
        def weight = 5
      end
    RUBY
  }.freeze

  def test_the_booted_app_says_which_defs_stand
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each { |path, text| File.write(File.join(dir, path), text) }
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      answers = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).def_answers
      shelf = "app/models/shelf_tag.rb"
      assert_includes answers.loaded, shelf
      assert_includes answers.live, "#{shelf}:2:code"
      refute_includes answers.live, "#{shelf}:3:size"
      assert_equal ["app/models/bin_tag.rb:2"], answers.shadowed["#{shelf}:5:name"]
      assert_equal ["app/models/bin_tag.rb:3"], answers.shadowed["#{shelf}:6:weight"]
      assert_nil answers.shadowed["#{shelf}:2:code"]

      boot = Sigfactory::Redefined::Boot.new(loaded: answers.loaded, live: answers.live, shadowed: answers.shadowed)
      texts = FILES.to_h { |path, _| [path, File.read(File.join(dir, path))] }
      places = Sigfactory::Redefined.places(texts, boot)
      refute places.key?([shelf, 2])
      assert_equal "the booted app answers size with another method on its owner", places[[shelf, 3]]
      assert_equal "app/models/bin_tag.rb:2 answers name in a class that inherits it", places[[shelf, 5]]
      refute places.key?([shelf, 6])
      assert_equal "TagWrap#label at app/models/tag_wrap.rb:2 answers label in a class that inherits it", places[[shelf, 7]]
    end
  end
end
