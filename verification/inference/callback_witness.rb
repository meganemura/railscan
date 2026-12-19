# frozen_string_literal: true
require_relative "normal_callback"

# In-process only: the serialized evidence describes a particular boot.
# Recheck the live methods and callback chain before serving any proof.
class CallbackWitness
  def initialize(klass, path, boot:, before:, entry:, macro:)
    @klass, @path = klass, File.realpath(path)
    @boot, @before, @entry, @macro = boot, before, entry, macro
    @source = File.read(@path)
    @digest = Digest::SHA256.hexdigest(@source)
    @chain = klass.public_send(:"_#{entry}_callbacks")
    @methods = definitions
  end

  def definitions
    owner = Prism.parse(@source).value.statements.body.first
    owner.body.body.grep(Prism::DefNode).reject(&:receiver).to_h do |fn|
      method = @klass.instance_method(fn.name)
      file,line = method.source_location
      return unless method.owner.equal?(@klass) && file && File.realpath(file) == @path && line == fn.location.start_line
      [fn.name,method]
    end
  rescue NameError, Errno::ENOENT
    nil
  end

  def project(proof,boot:,effects:)
    return unless @boot && @boot == boot && effects && effects[:boot] == boot && effects[:preserves] == true
    return unless effects[:dependencies]&.any? && effects[:digest] == @digest
    return unless @klass.name && Object.const_get(@klass.name).equal?(@klass)
    return unless @methods && Digest::SHA256.file(@path).hexdigest == @digest && definitions == @methods
    chain = @klass.public_send(:"_#{@entry}_callbacks")
    return unless chain.equal?(@chain) && chain.to_a.one?
    cb = chain.first
    return unless cb.kind == :before && cb.filter == @before
    return unless %i[@if @unless].all? { |ivar| cb.instance_variable_get(ivar) == [] }
    evidence = {boot:,source:@digest,owner:@klass.name,kind:cb.kind,filter:cb.filter,
      methods:@methods.transform_values(&:source_location),effects:,
      requires:"standard callback entry on same object, no skipped invocation or reentry, unchanged boot"}
    edge = {entry:@entry,before:@before,macro:@macro,owner:@klass.name,digest:@digest,
      mandatory:true,same_receiver:true,complete:true,preserves:true,dependencies:[evidence]}
    NormalCallback.project(@source,proof,edge)
  rescue NameError, Errno::ENOENT
    nil
  end
end
