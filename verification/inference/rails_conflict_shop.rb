# frozen_string_literal: true
require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mktmpdir do |d|
  root = File.join(d,"shop")
  prepare(root)
  path = "#{root}/app/services"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 7; end\n")
  File.write("#{path}/parcel_card.rb", <<~SRC)
    class ParcelCard
      def ticket = ParcelTicket.new
      def label = "Shop"
      def cost = 3
    end
  SRC
  File.write("#{path}/foreign_ticket.rb", "class ForeignTicket; def stamp = 41; def mark = 99; end\n")
  File.write("#{path}/other_card.rb", <<~SRC)
    class OtherCard
      def ticket = ForeignTicket.new
      def label = "Shop"
      def cost = 3
    end
  SRC
  File.write("#{path}/gift_card.rb", <<~SRC)
    class GiftCard < ParcelCard
      delegate :ticket, :label, :cost, to: :ordinary
      def ordinary = OtherCard.new
    end
  SRC
  File.write("#{path}/parcel_presenter.rb", <<~SRC)
    class ParcelPresenter
      def gift = GiftCard.new
      def print_stamp = gift.ticket.stamp
      def up = gift.label.upcase
      def amount = gift.cost.abs
    end
  SRC
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  exercise = lambda do
    Bundler.with_unbundled_env do
      env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => File.join(root,"Gemfile") }
      script = <<~RUBY
        view = ParcelPresenter.new
        p [:actual,view.print_stamp,view.up,view.amount]
        raise unless [view.print_stamp,view.up,view.amount] == [41,"SHOP",3]
      RUBY
      system(env, "bundle", "exec", "ruby", "-r./config/environment", "-e", script, chdir: root, exception: true)
    end
  end
  generate = lambda do
    cli = Sigfactory::CLI.new(root:, stdout: StringIO.new)
    raise unless cli.run(["rbs"]).zero?
    reader, facts = Sigfactory::CLI.new(root:).send(:prepare, frozen: true)
    raise unless reader && facts.types_from_bodies
    reader
  end
  exercise.call
  reader = generate.call
  calls,notes = observations(reader)
  p [calls.size,notes.values.sum,calls.map { _1[1] }.tally]
  p calls.select { _1.first.first.end_with?("parcel_presenter.rb") }
  %w[parcel_card gift_card parcel_presenter].each do |id|
    p [id, File.readlines("#{root}/sig/sigfactory/#{id}.rbs").grep(/def (ticket|label|cost|print_stamp|up|amount):/).map(&:strip)]
  end
  p with_libraries(root,reader,true).first
  exercise.call
  after, later = observations(generate.call)
  p [after.size, later.values.sum, notes == later]
end
