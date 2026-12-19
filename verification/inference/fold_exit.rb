# frozen_string_literal: true
require_relative "fold_storage"

module FoldExit
  module_function

  # A successful call to Class#new discards the value of initialize.
  # Its body may return the storage value only if both assignments are tails.
  def derive(proof,init)
    return unless proof && init.name == :initialize && !init.receiver
    return unless proof.fetch(:source).first == Digest::SHA256.hexdigest(init.slice)
    branch = init.body.body.last
    arms = [branch.statements,branch.subsequent.statements]
    offsets = arms.map do |arm|
      tail = arm.body.last
      return unless Prism::InstanceVariableWriteNode === tail && tail.name == proof.fetch(:field)
      tail.location.start_offset
    end
    return unless offsets == proof.fetch(:sites).map(&:last)
    {normal:proof.fetch(:post_init),offsets:,constructor:"instance",rbs:"void",
      requires:"ordinary Class#new, normal branch completion",verified:false}
  end
end
