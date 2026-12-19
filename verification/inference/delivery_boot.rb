# frozen_string_literal: true
require "digest"
require "json"
# Read definitions only. Match the live chain to static source before
# allowing a normal-return callback proof. Opaque hooks invalidate it.
module DeliveryBoot
  module_function
  def snapshot
    jobs = ActiveJob::Base.descendants.filter_map do |klass|
      next unless klass.name
      chain = klass._perform_callbacks.filter_map do |cb|
        next unless %i[before around].include?(cb.kind)
        loc = cb.filter.source_location if cb.filter.is_a?(Proc)
        if loc && loc.first.start_with?("#{Rails.root}/app/") && File.file?(loc.first)
          {kind:cb.kind.to_s,path:loc.first.delete_prefix("#{Rails.root}/"),line:loc.last,
           sha:Digest::SHA256.file(loc.first).hexdigest}
        else
          {kind:cb.kind.to_s,opaque:true}
        end
      end
      ["::#{klass.name}",{chain:,owner:klass.instance_method(:perform).owner.name,
        later:klass.method(:perform_later).owner.name}]
    end.to_h
    models = ActiveRecord::Base.descendants.filter_map do |klass|
      next unless klass.name && !klass.abstract_class?
      ["::#{klass.name}",{primary_key:klass.primary_key,reader:klass.instance_method(:id).owner.name,
        global_id:klass.ancestors.include?(GlobalID::Identification)}]
    end.to_h
    {jobs:,models:}
  end

  def check(snapshot,owner,rule,tasks)
    job = snapshot[:jobs][owner]
    return "job owner" unless job && "::#{job[:owner]}" == owner && job[:later] == "ActiveJob::Enqueuing::ClassMethods"
    expected = rule[:identity] ? [] : [{kind:"around",path:rule[:path],line:rule[:line],sha:rule[:sha]}]
    return "callback chain" unless job[:chain] == expected
    tasks.each do |task|
      proof = task[:proof]
      return "unproved task" unless proof
      model = snapshot[:models][proof[:model]]
      return "missing model" unless model
      if task[:project_id]
        return "primary key" unless model[:primary_key] == "id" && model[:reader] == "ActiveRecord::AttributeMethods::PrimaryKey"
      elsif !model[:global_id]
        return "serializer"
      end
    end
    nil
  end
end
