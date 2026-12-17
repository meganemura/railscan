# frozen_string_literal: true

require_relative "../dependencies/method_digests"
require "json"

# Run in the target bundle. Check the active lookup chain, including
# generated methods whose source location points inside the generator.
module FormatEvidence
  module_function

  def reviewed?(method, owner, key)
    return false unless method.owner.equal?(owner) && method.original_name == method.name

    path, line = method.source_location
    root = Gem.loaded_specs.fetch("actionpack").full_gem_path + "/"
    return false unless path&.start_with?(root)

    body = MethodDigests.around(File.binread(path), line)
    return false unless body&.key == key

    lock_key = MethodDigests.key("actionpack", path.delete_prefix(root), body)
    MethodDigests.lock.dig(lock_key, "reviewed")&.key?(body.digest)
  end

  def proven?(owner, names)
    controller = Object.const_get(owner)
    responder = ActionController::MimeResponds
    collector = responder::Collector
    generator = AbstractController::Collector
    build = collector.method(:new)
    generated = "AbstractController::Collector.generate_method_for_mime@0"
    controller < ActionController::Base &&
      reviewed?(controller.public_instance_method(:respond_to), responder, "ActionController::MimeResponds#respond_to@0") &&
      build.owner == Class && build.source_location.nil? &&
      collector.instance_method(:initialize).owner == collector &&
      reviewed?(collector.public_instance_method(:custom), collector, "ActionController::MimeResponds::Collector#custom@0") &&
      reviewed?(generator.method(:generate_method_for_mime), generator.singleton_class, generated) &&
      names.all? do |name|
        Mime[name.to_sym] && reviewed?(collector.public_instance_method(name), generator, generated)
      end
  rescue NameError
    false
  end
end

if $PROGRAM_NAME == __FILE__
  require File.expand_path("config/environment")
  owners = JSON.parse(File.read(ARGV.fetch(0)))
  File.write(ARGV.fetch(1), JSON.generate(owners.select { |owner, names| FormatEvidence.proven?(owner, names) }))
end
