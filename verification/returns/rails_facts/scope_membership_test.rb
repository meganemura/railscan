# frozen_string_literal: true

require_relative "derive"
require "tmpdir"

Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/app")
  Dir.mkdir("#{root}/db")
  File.write("#{root}/db/schema.rb", <<~SCHEMA)
    create_table "ships" do |t|
      t.integer "port_id"
    end
    create_table "ports" do |t|
      t.string "code"
    end
  SCHEMA
  File.write("#{root}/app/domain.rb", <<~APP)
    class Ship < ApplicationRecord
      belongs_to :port
      scope :at, ->(ports) { where(port_id: ports) }
    end
    class Port < ApplicationRecord
    end
  APP
  run = lambda do |primary,disabled|
    boot = %w[Ship Port].to_h do |model|
      columns = model == "Ship" ? %w[id port_id] : %w[id code]
      [model,{"table"=>model.tableize,"columns"=>columns,"primary_key"=>model == "Ship" ? "id" : primary,
              "types"=>columns.to_h { [_1,"ActiveModel::Type::Integer"] },
              "associations"=>{"port"=>"Port"},
              "methods"=>(columns+%w[port self.at]).to_h { [_1,{}] }}]
    end
    job = RailsFacts::Derive.new(root,boot,[],disabled)
    job.run
    job.rows.find { _1[:kind] == :scope }.fetch(:deps).last.first.fetch(:type)
  end
  raise unless run.call("id",[]) == "(::Array[::Port] | ::Array[::Integer] | ::Port::ActiveRecord_Relation)"
  raise if run.call("code",[]).include?("Relation")
  raise if run.call("id",["relation_membership"]).include?("Relation")
end
