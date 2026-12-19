# frozen_string_literal: true
require "active_record"
require "sqlite3"
require "json"
require "digest"

ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:topics) { |t| t.boolean :enabled, null:false }
  create_table(:alerts) { |t| t.integer :topic_id, null:false; t.string :reason, null:false }
  add_index :alerts, :topic_id, unique:true
end

class Topic < ActiveRecord::Base
  scope :enabled, -> { where(enabled:true) }
  scope :ordered, -> { order(:id) }
  attr_accessor :score

  def visible?(viewer)
    viewer != id
  end

  def self.top(viewer)
    ranked(viewer).first
  end

  def self.ranked(viewer)
    counts = Alert.group(:topic_id).count
    Topic.enabled.order(:id).select { |t| t.visible?(viewer) }.map do |t|
      t.score = counts[t.id].to_i
      t
    end
  end
end

class Alert < ActiveRecord::Base
  def self.insert_missing(reason)
    Topic.enabled.ordered.filter_map do |t|
      create!(topic_id: t.id, reason: reason)
    rescue ActiveRecord::RecordNotUnique
      nil
    end
  end

  def self.first_id(reason)
    issue(reason).first&.id
  end

  def self.issue(reason)
    Topic.enabled.ordered.filter_map do |t|
      find_or_create_by!(topic_id: t.id, reason: reason)
    rescue ActiveRecord::RecordNotUnique
      nil
    end
  end
end

if $PROGRAM_NAME == __FILE__
  a,b = 2.times.map { Topic.create!(enabled:true) }
  Topic.create!(enabled:false)
  Alert.create!(topic_id:a.id,reason:"already")
  begin
    Alert.issue("next")
    raise "missing RecordNotFound"
  rescue ActiveRecord::RecordNotFound
    # The uniqueness conflict is translated by create_or_find_by!.
  end
  result = Alert.insert_missing("next")
  raise unless Alert.insert_missing("next").empty?
  raise unless Topic.top(a.id).is_a?(Topic)
  Topic.update_all(enabled:false)
  raise unless Topic.top(nil).nil? && Alert.first_id("empty").nil?
  Topic.where(id:[a.id,b.id]).update_all(enabled:true)
  selected = Topic.ranked(a.id)
  raise unless result.size == 1 && result.first.topic_id == b.id && result.first.is_a?(Alert)
  raise unless selected.map(&:id) == [b.id] && selected.first.score == 1
  Alert.where(topic_id:a.id).update_all(reason:"next")
  raise unless Alert.issue("next").size == 2
  puts JSON.generate(result:result.map { _1.class.name },selected:selected.map { _1.class.name },
    db:Alert.order(:topic_id).pluck(:topic_id,:reason))
  require_relative "relation_exits"
  source = File.read(__FILE__)
  samples = {"Topic.enabled.order(:id)"=>Topic.enabled.order(:id),"Topic.enabled.ordered"=>Topic.enabled.ordered}
  proofs = RelationExits.solve(source,[Topic,Alert],samples,__FILE__)
  raise unless proofs.keys.sort == %i[insert_missing issue ranked]
  puts JSON.generate(proofs)
end
