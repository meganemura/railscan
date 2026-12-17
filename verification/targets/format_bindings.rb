# frozen_string_literal: true

require "tmpdir"
require_relative "forwarded_results"

module OwnResults
  # A block parameter has one reaching definition when every use is a
  # direct registration. The reviewed responder supplies the value.
  module FormatBindings
    module_function

    def position(loc)
      [{ "line" => loc.start_line, "column" => loc.start_character_column },
       { "line" => loc.end_line, "column" => loc.end_character_column }]
    end

    def match(calls, node)
      matches = calls.select do |call|
        call["node"] == "block" && call["method_name"] == node.name.to_s &&
          call["start"] == position(node.location).first && call["end"] == position(node.message_loc).last
      end
      matches.first if matches.one?
    end

    def registrations(node, definition, calls)
      block = node.block
      return unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)

      params = block.parameters
      return unless params.is_a?(Prism::BlockParametersNode) && params.locals.empty?

      param = params.parameters&.requireds&.first
      return unless param.is_a?(Prism::RequiredParameterNode) && params.parameters.compact_child_nodes == [param]
      return if definition.locals.include?(param.name)

      allowed = [param]
      sites = block.body.body.map do |send|
        return unless send.is_a?(Prism::CallNode) && send.call_operator == "." && !send.arguments &&
                      send.name.match?(/\A[a-z][a-z0-9_]*\z/) &&
                      send.block.is_a?(Prism::BlockNode) && !send.block.parameters

        read = send.receiver
        return unless read.is_a?(Prism::LocalVariableReadNode) && read.name == param.name && read.depth.zero?

        call = match(calls, send)
        return unless call && call["kind"] == "untyped" && call["receiver_type"] == "untyped"

        chain = call["receiver_chain"]
        return unless chain&.one? && chain.first["node"] == "lvar" &&
                      chain.first.values_at("start", "end") == position(read.location)

        allowed << read
        call
      end
      unsafe = block.breadth_first_search do |child|
        child.respond_to?(:name) && !allowed.include?(child) &&
          [param.name, :eval, :binding, :local_variable_set].include?(child.name)
      end
      sites unless unsafe
    end

    def candidates(app, document)
      found = {}
      responders = []
      document.fetch("files").each do |file|
        calls = Array(file["calls"])
        responders.concat(calls.select { _1["method_name"] == "respond_to" }.map { _1["self_type"] })
        next unless calls.any? { _1["method_name"] == "respond_to" }

        tree = Prism.parse_file(File.join(app, file["path"]))
        next unless tree.success?

        tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
          next unless klass.constant_path.is_a?(Prism::ConstantReadNode) && klass.body.is_a?(Prism::StatementsNode)

          owner = "::#{klass.constant_path.name}"
          klass.body.body.grep(Prism::DefNode).each do |definition|
            next if definition.receiver || !definition.body.is_a?(Prism::StatementsNode)

            definition.body.body.grep(Prism::CallNode).each do |node|
              next unless node.name == :respond_to && !node.receiver && !node.arguments

              call = match(calls, node)
              next unless call && call["kind"] == "typed" && call["self_type"] == owner &&
                          call["receiver_type"] == "self" && call["method_decls"] == ["::ActionController::MimeResponds#respond_to"]

              sites = registrations(node, definition, calls)
              next unless sites

              (found[owner] ||= []).concat(sites.map { [file["path"], *_1.values_at("start", "end", "method_name")] })
            end
          end
        end
      end
      found.select { |owner, _| responders.count(owner) == 1 }
    end

    def declarations(owners)
      owners.keys.sort.map do |owner|
        <<~RBS
          class #{owner}
            def respond_to: (*untyped mimes) ?{ (::ActionController::MimeResponds::Collector) -> untyped } -> untyped
          end
        RBS
      end.join + "class ::ActionController::MimeResponds::Collector\n" +
        owners.values.flatten.uniq.sort.map { "  def #{_1}: () ?{ () -> top } -> void\n" }.join + "end\n"
    end

    def exact?(before, after, sites)
      return false unless ForwardedResults.improves?(before, after)

      states = ->(doc) { doc.fetch("files").map { _1.values_at("path", "status", "unchecked", "diagnostics") } }
      return false unless states.call(before) == states.call(after)

      expected = ForwardedResults.calls_by_site(before)
      sites.each do |site|
        return false unless expected[site] == ["untyped"]

        expected[site] = ["typed"]
      end
      expected == ForwardedResults.calls_by_site(after)
    end

    def apply(app, work, before, lines)
      groups = candidates(app, before)
      return if groups.empty?

      base = File.join(app, "sig/sigfactory/action_controller/mime_responds.rbs")
      shape = "  def respond_to: (*untyped mimes) ?{ (untyped) -> untyped } -> untyped"
      return unless File.file?(base) && File.readlines(base, chomp: true).drop(1) == ["module ::ActionController::MimeResponds", shape, "end"]

      Dir.mktmpdir("formats", work) do |dir|
        request = File.expand_path("request.json", dir)
        reply = File.expand_path("reply.json", dir)
        File.write(request, JSON.generate(groups.transform_values { |sites| sites.map(&:last).uniq }))
        _, ok = OwnResults.sh(app, "bundle", "exec", "ruby", File.expand_path("format_evidence.rb", __dir__), request, reply)
        return unless ok && File.file?(reply)

        owners = JSON.parse(File.read(reply))
        return if owners.empty?

        trial = File.join(dir, "app")
        FileUtils.cp_r(app, trial)
        File.open("#{trial}/sig/own_results/results.rbs", "a") { _1.write(declarations(owners)) }
        ForwardedResults.regenerate(trial)
        after = OwnResults.scarp(trial, "#{dir}/calls-after.json", calls: true)
        return unless exact?(before, after, groups.slice(*owners.keys).values.flatten(1))
        return unless OwnResults.check_lines(trial, "#{dir}/check-after.jsonl") == lines

        FileUtils.mv("#{app}/sig", "#{dir}/original")
        FileUtils.mv("#{trial}/sig", app)
        FileUtils.mv("#{trial}/.sigfactory/facts.json", "#{app}/.sigfactory/facts.json")
        %w[calls-after.json check-after.jsonl].each { FileUtils.mv("#{dir}/#{_1}", work) }
        after
      end
    end
  end
end
