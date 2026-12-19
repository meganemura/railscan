# frozen_string_literal: true

# A source location can be reused by class_eval. Require evidence from the
# actual method as well. These observations expire on replacement and say
# nothing about dispatch after the snapshot.
require_relative "../../lib/sigfactory/definitions"
require_relative "string_exits"

module Inference
  module LiveStrings
    module_function

    def proof(method)
      return unless defined?(RubyVM::InstructionSequence)
      code = RubyVM::InstructionSequence.of(method)&.to_a
      return unless code && code[9] == :method && code[12] == []
      StringExits.check(code[13])
    end

    def verify(method, request)
      return proof(method) unless request.key?("projection")
      require_relative "writer_result"
      frame = RubyVM::InstructionSequence.of(method)&.to_a or return
      file = File.join(Gem.loaded_specs.fetch(request.fetch("gem")).full_gem_path, request.fetch("path"))
      tree = Prism.parse_file(file)
      return unless tree.success?
      matches = []
      tree.value.breadth_first_search do |node|
        if node.is_a?(Prism::DefNode) && node.location.start_line == request.fetch("line") && node.name == method.name
          matches << node
        end
        false
      end
      return unless matches.one?
      result = WriterResult.projection(matches.first, frame) or return
      [result.first.to_s, result.last] if [result.first.to_s, result.last] == request.fetch("projection")
    end

    def snapshot(requests, root, evidence: false)
      definitions = Sigfactory::Definitions
      records = definitions.read(requests, root)
      raise "one definition per request" unless requests.all? { _1.fetch("keys").one? }
      requests.zip(records).to_h do |request, record|
        key = request.fetch("id")
        exits = ahead = nil
        state = record[:state]
        if record[:digest] != request.fetch("digest")
          state = "digest_changed"
        elsif state == "active"
          match = definitions::KEY.match(record[:key]) or raise "unexpected active definition"
          owner = definitions.constant(match[1])
          owner = owner.singleton_class if match[2] || match[3] == "."
          name = match[4].to_sym
          method = owner.instance_method(name)
          state = if method.owner != owner || !(exits = verify(method, request))
                    "unverified_instructions"
                  elsif !(ahead = definitions.ahead(owner, name)).empty?
                    "overridden"
                  elsif method != owner.instance_method(name)
                    "changed_during_read"
                  else
                    "observed"
                  end
        end
        facts = [record.values_at(:gem, :version, :path, :key, :digest, :state, :detail), exits, ahead]
        [key, evidence ? [state, facts] : state]
      end
    end
  end
end
