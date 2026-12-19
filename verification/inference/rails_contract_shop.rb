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
    def card = ParcelCard.new
    def spare = (ParcelCard.new if Time.now.to_i.odd?)
    private
  SRC
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  cli = Sigfactory::CLI.new(root:, stdout: StringIO.new)
  raise unless cli.run(["rbs"]).zero?
  reader, facts = Sigfactory::CLI.new(root:).send(:prepare, frozen: true)
  raise unless reader && facts.types_from_bodies
  calls,notes = observations(reader)
  p [calls.size,notes.values.sum,calls.map { _1[1] }.tally]
  %w[receipt_mailer receipt_mailer/helper_methods].each do |id|
    lines = File.readlines("#{root}/sig/sigfactory/#{id}.rbs").grep(/def (store_name|title|cost|spare_title|card|spare):/)
    p [id,lines.map(&:strip)]
  end
end
