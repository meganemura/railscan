module Exits
  # Class guards and raising conversions: collect values only on normal paths.
  def alternatives(owner,node)
    return unless node.is_a?(Prism::CaseNode) && node.predicate.is_a?(Prism::LocalVariableReadNode) && !node.else_clause
    variable = node.predicate.slice
    outcomes = node.conditions.map do |arm|
      return unless arm.conditions.one? && arm.statements.body.one?
      klass = resolve(owner,arm.conditions.first.slice)
      return unless klass.is_a?(Class) && klass.name
      value = arm.statements.body.first
      return unless value.slice == variable ||
        (value.is_a?(Prism::CallNode) && value.name == :new && value.receiver &&
        value.slice == "#{value.receiver.slice}.new(#{variable})" &&
        (klass = resolve(owner,value.receiver.slice)).is_a?(Class) && klass.method(:new).owner == Class)
      fact(["normal case arm",arm.slice,"standard class match/constructor"],"::#{klass.name}")
    end
    fact("unmatched case yields nil",(outcomes.uniq+["nil"]).join(" | "))
  end

  def contextual(owner,singleton,n,depth,selector)
    if n.is_a?(Prism::IfNode) && n.predicate.slice.match?(/\A\w+\.nil\?\z/) && n.statements.slice == "nil"
      other = n.subsequent&.statements&.body&.first
      if other.is_a?(Prism::CallNode) && other.receiver && other.slice.match?(/\A[A-Z]\w*\.new\(Integer\(\w+\)\)\z/)
        target = resolve(owner,other.receiver.slice)
        return fact(["nil or constructor; failing conversion raises",target.name],"::#{target.name} | nil") if target.is_a?(Class) && target.method(:new).owner == Class
      end
    end
    return unless n.is_a?(Prism::CallNode) && !singleton
    if selector == :cast && n.slice == "super&.upcase" && owner.is_a?(Class) && owner < ActiveModel::Type::String &&
        owner.instance_method(:cast).super_method&.owner == ActiveModel::Type::String.instance_method(:cast).owner
      return fact("standard ActiveModel String cast; nil skips upcase, String#upcase returns String","::String | nil")
    end
    if n.slice == "model_name.human"
      hosts = ActiveRecord::Base.descendants.select { _1.singleton_class.ancestors.include?(owner) }
      return fact(["ActiveModel naming, standard translations",hosts.map(&:name).sort],"::String") if hosts.any?
    end
    if selector == :full_messages && n.slice == "super.uniq" && ActiveModel::Errors.instance_method(:full_messages).owner == owner &&
        ActiveModel::Errors.instance_method(:full_messages).super_method&.owner == ActiveModel::Errors
      return fact("ActiveModel full_messages then Array#uniq","::Array[::String]")
    end
    if n.receiver&.slice == "full_messages" && n.name == :join && ActiveModel::Errors.ancestors.include?(owner)
      parent = ActiveModel::Errors.instance_method(:full_messages)
      type = infer(parent.owner,false,parent,depth+1)
      return fact("normal Array#join","::String") if type == "::Array[::String]"
    end
    return if n.receiver || n.block
    helpers = ActionMailer::Base.descendants.select { _1._helpers.ancestors.include?(owner) }
    return if helpers.empty?
    if n.name == :link_to && n.arguments&.arguments&.size == 2 &&
        helpers.none? { _1._helpers.method_defined?(:link_to) } &&
        ActionView::Base.instance_method(:link_to).owner == ActionView::Helpers::UrlHelper
      return fact(["ActionView link_to returns HTML string",helpers.map(&:name)],"::String")
    end
    return unless helpers.all? { _1._helpers.method_defined?(n.name) }
    targets = helpers.map { _1._helpers.instance_method(n.name) }
    return unless targets.map(&:owner).uniq.one?
    fact(["mailer helper reachability",helpers.map(&:name),targets.first.owner.name],nil)
    infer(targets.first.owner,false,targets.first,depth+1)
  end
end
