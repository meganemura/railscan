# frozen_string_literal: true

# Recover the container when a marker on a value hides a literal hash.
# Neither keys nor values stay fixed when another reference mutates it.
require "tmpdir"
require_relative "forwarded_results"

module OwnResults
  module MemoHashes
    module_function

    HASH = "::Hash[untyped, untyped]"
    Pair = Data.define(:owner, :path, :reader, :variable, :caller, :merge)

    def sole(node)
      body = node.is_a?(Prism::ProgramNode) ? node.statements : node.body
      body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
    end

    def plain?(spaces, owner, names)
      rows = spaces.select { _1["name"] == owner }
      return false unless rows.one?
      row = rows.first
      return false unless row["kind"] == "class" && row.key?("superclass") && !row["superclass"]
      return false unless %w[includes prepends generated_methods gem_methods].all? { row[_1] == [] }
      return false if spaces.any? { _1["superclass"] == owner }

      names.all? do |name|
        defs = row.fetch("defined_methods").select { _1["name"] == name && _1["singleton"] == false }
        defs.one? && defs.first["visibility"] == "private" && defs.first["parameters"] == []
      end
    end

    def pair(root, path, owner, name, source, spaces)
      parse = Prism.parse_file(File.join(root, path))
      return unless parse.success?
      klass = sole(parse.value)
      return unless klass.is_a?(Prism::ClassNode) && !klass.superclass && klass.constant_path.slice == owner
      return unless klass.body.is_a?(Prism::StatementsNode)

      defs = klass.body.body.grep(Prism::DefNode).reject { _1.receiver || _1.parameters }
      reader = defs.find { _1.name.to_s == name } or return
      write = sole(reader)
      return unless write.is_a?(Prism::InstanceVariableOrWriteNode) && write.value.is_a?(Prism::HashNode)
      variable = write.name.to_s
      return unless source.writes.fetch(["::#{owner}", :instance, variable], 0) == 1
      return if source.kinds["::#{owner}"] != :class

      # A second writer or an escaped reference can change dispatch.
      dynamic = %i[eval binding instance_eval instance_exec class_eval module_eval send __send__ public_send
                   instance_variable_set remove_instance_variable attr attr_writer attr_accessor define_method
                   alias_method prepend include extend]
      reads = []
      todo = [klass]
      until todo.empty?
        node = todo.pop
        return if node.is_a?(Prism::InstanceVariableReadNode) && node.name == write.name
        return if node.is_a?(Prism::CallNode) && dynamic.include?(node.name)
        reads << node if node.is_a?(Prism::CallNode) && node.name == reader.name
        return if node.is_a?(Prism::SymbolNode) && node.unescaped == name
        return if node.is_a?(Prism::AliasMethodNode) || node.is_a?(Prism::SingletonClassNode)
        todo.concat(node.compact_child_nodes)
      end
      hits = defs.select do |item|
        call = sole(item)
        next unless call.is_a?(Prism::CallNode) && call.name == :merge && !call.block && !call.safe_navigation?
        recv = call.receiver
        recv.is_a?(Prism::CallNode) && !recv.receiver && !recv.arguments && !recv.block && recv.name == reader.name
      end
      return unless hits.one? && reads == [sole(hits.first).receiver]
      return if OwnResults.early_exit?(reader) || OwnResults.early_exit?(hits.first)
      caller = hits.first.name.to_s
      return unless plain?(spaces, owner, [name, caller])
      return if spaces.any? do |space|
        space["name"] == owner && space.fetch("defined_methods").any? { _1["name"] == "#{variable.delete_prefix("@")}=" }
      end
      return unless [name, caller].all? { source.defs["::#{owner}##{_1}"]&.then { |d| d != :twice && d.path == path } }

      Pair.new("::#{owner}", path, name, variable, caller, sole(hits.first).location)
    end

    def candidates(root, source, batch)
      spaces = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("namespaces")
      batch.fetch("files").flat_map do |file|
        file.fetch("diagnostics").filter_map do |row|
          next unless row["code"] == "Ruby::MethodBodyTypeMismatch"
          next unless row["header"].to_s.include?("::Hash[::Symbol, #{PROBE}]")
          ctx = row["context"] or next
          next unless ctx["class_name"] && ctx["class_name"] == ctx["self_type"]

          pair(root, file.fetch("path"), ctx["class_name"].delete_prefix("::"), ctx["method_name"], source, spaces)
        end
      end
    end

    def confirmed?(document, pair)
      files = document.fetch("files").select { _1["path"] == pair.path }
      return false unless files.one? && files.first["status"] == "typed" && Array(files.first["unchecked"]).empty?

      calls = Array(files.first["calls"])
      reader = calls.select { _1["method_name"] == pair.reader }
      return false unless reader.one? && reader.first["method_decls"] == ["#{pair.owner}##{pair.reader}"] &&
                          reader.first["return_type"] == HASH && reader.first["kind"] == "typed"

      loc = pair.merge
      hits = calls.select do |call|
        call["method_name"] == "merge" &&
          call["start"].values_at("line", "column") == [loc.start_line, loc.start_character_column] &&
          call["end"].values_at("line", "column") == [loc.end_line, loc.end_character_column]
      end
      hits.one? && hits.first.values_at("kind", "method_decls", "receiver_type", "return_type") ==
        ["typed", ["::Hash#merge"], HASH, HASH]
    end

    # Another file can write through an alias without naming the class.
    # A computed method name gives no evidence about the target.
    def outside_write?(app, document, pair)
      unsafe = %i[eval binding instance_eval instance_exec class_eval module_eval instance_variable_set
                  remove_instance_variable define_method]
      sends = %i[send public_send __send__]
      document.fetch("files").any? do |file|
        path = file.fetch("path")
        next false unless path.end_with?(".rb")
        next true unless file["status"] == "typed" && Array(file["unchecked"]).empty?

        tree = Prism.parse_file(File.join(app, path))
        next true unless tree.success?
        todo = [tree.value]
        until todo.empty?
          node = todo.pop
          todo.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::CallNode)
          return true if unsafe.include?(node.name)
          next unless sends.include?(node.name)

          target = node.arguments&.arguments&.first
          return true unless target.is_a?(Prism::SymbolNode)
          return true if (unsafe + sends).include?(target.unescaped.to_sym) || target.unescaped == pair.reader
        end
        false
      end
    end

    def apply(app, work, source, typed, ivars, number, before, lines)
      batch = JSON.parse(File.read("#{work}/probe-#{number}.json"))
      pairs = candidates(app, source, batch)
      return before unless pairs.one?
      pair = pairs.first
      return before if outside_write?(app, before, pair)
      return before if ivars.key?([pair.owner, pair.variable])
      methods, headers = OwnResults.skeleton(app)
      extra = {}
      [pair.reader, pair.caller].each do |name|
        key = "#{pair.owner}##{name}"
        line = methods[key]
        return before unless !typed.key?(key) && line && !line.overloaded && line.text.start_with?("  private def ") &&
                             line.text.end_with?(" -> untyped\n")

        extra[key] = [line.text.delete_suffix(" -> untyped\n"), HASH]
      end
      Dir.mktmpdir("memo", work) do |dir|
        copy = "#{dir}/app"
        FileUtils.cp_r(app, copy)
        output = "#{dir}/calls.json"
        refresh = lambda do |results|
          OwnResults.write_own(copy, source.kinds, headers, results, ivars)
          ForwardedResults.regenerate(copy)
          FileUtils.rm_f(output)
          OwnResults.scarp(copy, output, calls: true)
        end
        # Observe the merge before giving its caller an expected result.
        first = refresh.call(typed.merge(extra.except("#{pair.owner}##{pair.caller}")))
        return before unless confirmed?(first, pair)

        trial = refresh.call(typed.merge(extra))
        return before unless confirmed?(trial, pair) && ForwardedResults.improves?(before, trial)
        coverage = ->(doc) { doc.fetch("files").map { _1.values_at("path", "status", "unchecked") }.tally }
        return before unless coverage.call(before) == coverage.call(trial)
        checked = "#{dir}/check.jsonl"
        return before unless OwnResults.check_lines(copy, checked) == lines
        return before unless FileUtils.compare_file("#{work}/check-after.jsonl", checked)

        FileUtils.mv("#{app}/sig", "#{dir}/old")
        FileUtils.mv("#{copy}/sig", "#{app}/sig")
        FileUtils.mv(output, "#{work}/calls-after.json")
        typed.merge!(extra)
        trial
      end
    end
  end
end
