# frozen_string_literal: true
require_relative "relation_exits"

module RelationConstructor
  module_function

  def returned_receiver?(fn)
    return unless !fn.receiver && Prism::StatementsNode === fn.body
    Prism::SelfNode === fn.body.body.last && !RelationExits.transfers?(fn.body)
  end

  def analyze(owner,host,fn,call,file)
    return unless call.name == :map && RelationExits.param(call.block)
    body = call.block.body
    return unless Prism::StatementsNode === body && body.body.one?
    step = body.body.first
    return unless Prism::CallNode === step && !step.safe_navigation? && !step.block && !step.attribute_write?
    make = step.receiver
    return unless Prism::CallNode === make && make.name == :new && !make.block &&
      !make.safe_navigation? && (!make.receiver || Prism::SelfNode === make.receiver)
    return unless owner.method(:new).owner == ActiveRecord::Inheritance::ClassMethods
    return unless owner.descendants.empty? && owner.public_method_defined?(step.name)
    definitions = host.body.body.grep(Prism::DefNode).select { _1.name == step.name && !_1.receiver }
    return unless definitions.one?
    callee = definitions.first
    return unless returned_receiver?(callee)
    target = owner.instance_method(callee.name)
    return unless target.owner == owner && target.source_location == [file,callee.location.start_line]
    {normal:"::#{owner.name}",method:callee.name,target:target.owner.name,tail:"self",
     constructor:make.location.start_offset,caller:fn.name,callee:callee.location.start_offset,
     depends:"No new subclass or override, ordinary Class#new and Active Record inheritance"}
  end
end

module ConstructorCase
  METHODS = <<~'APP'
    def prepare(text)
      self.reason = text
      self
    end

    def self.assemble(text)
      Topic.enabled.ordered.map do |topic|
        new(topic_id: topic.id).prepare(text)
      end
    end

    def self.preview(text)
      assemble(text).first
    end
  APP

  def self.add(source)
    source.sub("class Alert < ActiveRecord::Base\n") { |header| header + METHODS }
  end
end
