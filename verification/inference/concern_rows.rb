# frozen_string_literal: true
require "json"
require "digest"

module ConcernRows
  module_function

  # Input format from rails_facts/check_new.rb. Rows alone have no provenance.
  def import(bytes,hosts,boot,manifest)
    digest = Digest::SHA256.hexdigest(bytes)
    return [] unless boot && manifest[:boot] == boot && manifest[:sha] == digest
    rows = JSON.parse(bytes)
    return [] unless Array === rows && rows.all? { |r| Array === r && r.size == 4 && r.all? { String === _1 } }
    groups = rows.group_by { |owner,kind,name,_| [owner.delete_prefix("::"),kind,name] }
    hosts.flat_map do |host|
      groups.filter_map do |(owner,kind,name),group|
        next unless kind == "instance" && group.one? && host.public_method_defined?(name)
        impl = host.instance_method(name)
        next unless impl.owner.name == owner && impl.arity.zero? && impl.source_location
        evidence = manifest.fetch(:bindings).select do |b|
          b[:host] == host.name && b[:row] == group.first && b[:location] == impl.source_location
        end
        next unless evidence.one?
        entry = evidence.first
        next unless entry[:hold] == [] && entry[:dependencies]&.any?
        {boot:,host:host.name,owner:,name:name.to_sym,arity:0,type:group.first.last,
          location:impl.source_location,hold:[],dependencies:entry[:dependencies]+[digest]}
      end
    end
  rescue JSON::ParserError
    []
  end
end
