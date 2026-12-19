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
  File.write("#{path}/foreign_ticket.rb","class ForeignTicket; def stamp = :elsewhere; end\n")
  File.write("#{root}/app/mailers/other_mailer.rb", <<~SRC)
    class OtherMailer < ActionMailer::Base
      helper_method :ticket, :label, :cost
      def ticket = ForeignTicket.new
      def label = "Other"
      def cost = 5
      def preview
        render_to_string(template: "receipt_mailer/receipt", formats: [:html])
      end
    end
  SRC
  folder = "#{root}/app/views/receipt_mailer"
  FileUtils.mkdir_p(folder)
  File.write("#{folder}/receipt.html.erb","<%= ticket.stamp %> <%= label.upcase %> <%= cost.abs %>\n")
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true\nSigfactory.check_templates = true" }
  exercise = lambda do
    Bundler.with_unbundled_env do
      env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => File.join(root,"Gemfile") }
      script = <<~RUBY
        other = OtherMailer.new
        text = other.view_context.render(template: "receipt_mailer/receipt", formats: [:html])
        p [:other,text.strip]
        raise unless text.strip == "elsewhere OTHER 5"
        view = ReceiptMailer.new.view_context
        p [:actual,view.ticket.stamp,view.label.upcase,view.cost.abs]
        raise unless [view.ticket.stamp,view.label.upcase,view.cost.abs] == [7,"SHOP",3]
      RUBY
      system(env, "bundle", "exec", "ruby", "-r./config/environment", "-e", script, chdir: root, exception: true)
    end
  end
  generate = lambda do
    cli = Sigfactory::CLI.new(root:, stdout: StringIO.new)
    raise unless cli.run(["rbs"]).zero?
    fresh = Sigfactory::CLI.new(root:)
    reader, facts = fresh.send(:prepare, frozen: true)
    contracts = fresh.instance_variable_get(:@workspace).contracts
    all = Sigfactory::Templates.read(facts, contracts) + Sigfactory::Templates.routes(facts)
    reader.templating(all)
    reader.reread
    files = reader.call_files(all.map(&:checked))
    p files.map { |f| [f["path"], f["status"], f.fetch("calls",[]).map { |c| c.values_at("method_name","kind","method_decls") }, f.fetch("diagnostics",[]).size] }
    raise unless reader && facts.types_from_bodies
    p facts.templates.select { _1.path.include?("receipt.html") }.map { |row| [row.path,row.owners] }
    reader
  end
  exercise.call
  reader = generate.call
  calls,notes = observations(reader)
  p [calls.size,notes.values.sum,calls.map { _1[1] }.tally]
  p calls.select { %w[stamp upcase abs].include?(_1.first.last) }
  %w[receipt_mailer/helper_methods _views].each do |id|
    p [id, File.readlines("#{root}/sig/sigfactory/#{id}.rbs").grep(/def (ticket|label|cost|print_stamp|up|amount):/).map(&:strip)]
  end
  p notes.keys.map(&:first).tally
end
