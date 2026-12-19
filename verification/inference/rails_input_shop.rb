# frozen_string_literal: true

require_relative "shop_recursive"
raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
Dir.mktmpdir do |d|
  root = File.join(d,"shop")
  prepare(root)
  path = "#{root}/app/services"
  file = "#{root}/app/mailers/receipt_mailer.rb"
  File.write("#{path}/parcel_ticket.rb", "class ParcelTicket; def stamp = 7; end\n")
  File.write("#{path}/parcel_card.rb", <<~SRC)
    class ParcelCard
      def ticket = ParcelTicket.new
      def label = "Shop"
      def cost = 3
    end
  SRC
  File.write(file, File.read(file).sub("  private", <<~SRC))
    delegate :ticket, :label, :cost, to: :card
    helper_method :ticket, :label, :cost
    def card = ParcelCard.new
    private
  SRC
  File.write("#{path}/parcel_presenter.rb", <<~SRC)
    class ParcelPresenter
      include ReceiptMailer::HelperMethods
      def initialize(controller)
        @controller = controller
      end
      attr_reader :controller
      def print_stamp = ticket.stamp
      def up = label.upcase
      def amount = cost.abs
    end
  SRC
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  exercise = lambda do
    Bundler.with_unbundled_env do
      env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => File.join(root,"Gemfile") }
      script = <<~RUBY
        view = ParcelPresenter.new(ReceiptMailer.new)
        foreign = Object.new
        def foreign.stamp = :old_dispatch
        def foreign.mark = :changed_dispatch
        alt = Object.new
        alt.define_singleton_method(:ticket) { foreign }
        external = ParcelPresenter.new(alt)
        p [:external,external.print_stamp]
        p [:actual,view.print_stamp,view.up,view.amount]
        raise unless [view.print_stamp,view.up,view.amount] == [7,"SHOP",3]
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
  %w[receipt_mailer/helper_methods parcel_presenter].each do |id|
    p [id, File.readlines("#{root}/sig/sigfactory/#{id}.rbs").grep(/def (ticket|label|cost|print_stamp|up|amount):/).map(&:strip)]
  end
  p with_libraries(root,reader,true).first
  exercise.call
  after, later = observations(generate.call)
  p [after.size, later.values.sum, notes == later]
end
