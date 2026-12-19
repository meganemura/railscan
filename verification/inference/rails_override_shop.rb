# frozen_string_literal: true
require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mktmpdir do |d|
  root = File.join(d,"shop")
  prepare(root)
  file = "#{root}/app/mailers/receipt_mailer.rb"
  File.write("#{root}/app/services/parcel_card.rb", <<~SRC)
    class ParcelCard
      def title = "Shop"
      def cost = 3
    end
  SRC
  File.write(file, File.read(file).sub("  private", <<~SRC))
    delegate :title, :cost, to: :card
    delegate :title, to: :spare, prefix: true, allow_nil: true
    helper_method :title, :cost, :spare_title
    _helpers.module_eval { define_method(:title) { |*args, **kw, &blk| :foreign } }
    def card = ParcelCard.new
    def spare = (ParcelCard.new if Time.now.to_i.odd?)
    private
  SRC
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  Bundler.with_unbundled_env do
    env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => File.join(root,"Gemfile") }
    script = <<~RUBY
      view = Class.new do
        include ReceiptMailer._helpers
        def controller = ReceiptMailer.new
      end.new
      p [:actual,view.title,view.cost,view.store_name]
      raise unless view.title == :foreign && view.cost == 3
    RUBY
    system(env, "bundle", "exec", "ruby", "-r./config/environment", "-e", script, chdir: root, exception: true)
  end
  cli = Sigfactory::CLI.new(root:, stdout: StringIO.new)
  raise unless cli.run(["rbs"]).zero?
  reader, facts = Sigfactory::CLI.new(root:).send(:prepare, frozen: true)
  raise unless reader && facts.types_from_bodies
  p facts.views.find { _1.owner == "::ReceiptMailer" }.helper_methods.map { [_1.name,_1.inspect] }
  calls,notes = observations(reader)
  p [calls.size,notes.values.sum,calls.map { _1[1] }.tally]
  %w[receipt_mailer receipt_mailer/helper_methods].each do |id|
    lines = File.readlines("#{root}/sig/sigfactory/#{id}.rbs").grep(/def (store_name|title|cost|spare_title|card|spare):/)
    p [id,lines.map(&:strip)]
  end
end
