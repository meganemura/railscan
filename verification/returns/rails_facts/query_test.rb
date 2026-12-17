# frozen_string_literal: true

require_relative "derive"
require "tmpdir"

Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/db")
  Dir.mkdir("#{root}/app")
  File.write("#{root}/db/schema.rb", <<~SCHEMA)
    create_table "ships" do |t|
      t.integer "port_id", null: false
      t.string "name"
      t.integer "cost"
    end
    create_table "ports" do |t|
      t.string "city"
    end
  SCHEMA
  File.write("#{root}/app/ship.rb", <<~APP)
    class Ship < ActiveRecord::Base
      belongs_to :port
      scope :per_port, -> { group(:port_id) }
      scope :popular, -> { per_port.order(:id) }
      scope :by, ->(port) { where(port: port) }
      scope :members, ->(ports, port = nil) { q = where(port: ports); port ? q.where(port: port) : q.all }
      delegate :city, to: :port
    end
    class Port < ActiveRecord::Base
      has_many :ships
      has_many :broken, through: :shipps, source: :port
    end
    Card = Data.define(:name, :flag)
    Bad = Data.define(:name) do
      def name = 1
    end
    Ship.count
    Ship.popular.count
    Ship.group(:port_id, :name).count
    Ship.per_port.regroup(:name).maximum(:cost)
    Ship.group(dynamic).count
    Ship.group("ships.port_id").count
    Ship.group("others.port_id").count
    Ship.group(:port_id).unscope(:group).count
    Ship.none.count
    Ship.where(name: "a").minimum(:id)
    Ship.group(:port_id).count { |row| row.name }
    Ship.by(x).count
    def probe(xs)
      items = [*xs]
      items.count
      other = []
      other = xs
      other.count
    end
  APP
  d = RailsFacts::Derive.new(root)
  d.run
  d.write("#{root}/out")
  s = d.signatures
  raise unless s.fetch(["Ship","port_id"]) == "::Integer?" && s.fetch(["Ship","city"]) == "::String?"
  raise if s.key?(["Port","broken"])
  raise unless s.key?(["Ship","self.members"])
  actual = d.rows.select { _1[:kind] == :calculation }.map { _1[:type] }
  expected = ["::Integer", "::Hash[::Integer, ::Integer]", "::Hash[[::Integer, ::String?], ::Integer]",
              "::Hash[::String?, ::Integer?]", nil, "::Hash[::Integer, ::Integer]", nil, nil, "::Integer", "::Integer?", nil, "::Integer", "::Integer", nil]
  raise actual.inspect unless actual == expected
  products = RailsFacts::Products.emit(d.db,[])
  raise unless products.first[:rbs] && products.last[:held] == :override
  raise unless RailsFacts::Products.emit(d.db,["Data.define"]).all? { _1[:held] == :revoked }
end
