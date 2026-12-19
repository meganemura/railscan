# Isolated synchronous fixture. Hooks modify the observed modules.
class Prefix
  attr_reader :epoch, :chain
  def initialize(holder,name)
    @holder,@name,@epoch=holder,name,0
    @seen={}.compare_by_identity
    refresh
  end

  def refresh
    owner=@holder.public_instance_method(@name).owner
    list=@holder.ancestors
    raise "ambiguous occurrence" unless list.count(owner)==1
    prefix=list.take(list.index(owner)+1)
    return if prefix==@chain
    @epoch+=1
    @chain=prefix.freeze
    prefix.each do |mod|
      next if @seen[mod]
      @seen[mod]=true
      listener=self
      hooks=Module.new
      %i[method_added method_removed method_undefined].each do |event|
        hooks.define_method(event){|name| listener.changed(self,name); super(name)}
        hooks.send(:private,event)
      end
      mod.singleton_class.prepend(hooks)
    end
  rescue NameError
    @epoch+=1
    @chain=nil
  end

  def changed(mod,name)
    @epoch+=1 if name==@name && @chain&.include?(mod)
  end

  def observe(&work)
    TracePoint.new(:c_return) do |t|
      refresh if %i[prepend prepend_features include append_features extend extend_object].include?(t.method_id)
    end.enable(&work)
  end
end

parent=Class.new { def answer; 1; end }
child=Class.new(parent)
watch=Prefix.new(child,:answer)
raise unless watch.chain==[child,parent]
watch.observe do
  layer=Module.new
  child.prepend(layer)
  raise unless watch.chain==[layer,child,parent]
  before=watch.epoch
  layer.module_eval { def other; 2; end }
  raise unless watch.epoch==before
  layer.module_eval { def answer; 3; end }
  raise unless child.new.answer==3
  layer.remove_method(:answer)
  raise unless watch.epoch==before+2 && child.new.answer==1
  extra=Module.new
  layer.include(extra)
  raise unless watch.chain==[layer,extra,child,parent]
  extra.module_eval { def answer; 4; end }
  raise unless child.new.answer==4
  watch.refresh
  raise unless watch.chain==[layer,extra]
end
p watch.epoch
