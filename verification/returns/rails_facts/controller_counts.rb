# frozen_string_literal: true

module RailsFacts
  class ControllerCounts
    def initialize(job,paths,disabled)
      @job, @db = job,job.db
      @controllers, @trees = {}, {}
      return if disabled.include?("controller_counts")
      paths.each do |path|
        data = JSON.parse(File.read(path))
        next unless data["controllers"] && data.dig("inputs","files")
        files = data.dig("inputs","files")
        next unless %w[Gemfile.lock db/schema.rb].all? do |key|
          file = File.join(@db.root,key)
          File.file?(file) && files[key] == Digest::SHA256.file(file).hexdigest
        end
        data["controllers"].each do |controller|
          owner = controller["name"].delete_prefix("::")
          raise "conflicting controller inputs" if @controllers.key?(owner)
          @controllers[owner] = [controller,files,Digest::SHA256.file(path).hexdigest]
        end
      end
    end

    def definition(name)
      site = @ctrl["defined"][name] or return
      path = site["path"]
      return unless @files[path] && @files[path] == @db.sources[path]
      nodes = @trees[path] ||= @db.tree(path)
      candidates = nodes.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s == name && _1.location.start_line == site["line"] }
      candidates.first if candidates.one?
    end

    def nodes(fn)
      items = [fn]
      items.each { items.concat(_1.compact_child_nodes) }
      items
    end

    def finder(expr)
      return unless Prism::CallNode === expr && %i[find_by find_by! find].include?(expr.name) && !expr.block
      model, keys = @job.query.resolve(expr.receiver,nil)
      return unless model && keys == []
      [model,expr.name,expr.slice]
    end

    def receiver_from_callback(expr,fn)
      if Prism::CallNode === expr && !expr.receiver && !expr.arguments
        fn = definition(expr.name.to_s)
        return unless fn && Prism::StatementsNode === fn.body
        expr = fn.body.body.last
      end
      return unless Prism::LocalVariableReadNode === expr
      writes = @db.single_binding(nodes(fn),fn,expr.name)
      return unless writes.any? && writes.all? { Prism::LocalVariableWriteNode === _1 || Prism::LocalVariableOrWriteNode === _1 }
      results = writes.map { finder(_1.value) }
      return if results.include?(nil) || results.map(&:first).uniq.size != 1
      results
    end

    def infer(node,site)
      return unless node.name == :count && !node.arguments && !node.block && Prism::CallNode === node.receiver
      @ctrl,@files,digest = @controllers[site[:owner]]
      return unless @ctrl
      fn = @db.contexts[node].grep(Prism::DefNode).min_by { _1.location.length }
      return unless fn && @ctrl["actions"].include?(fn.name.to_s) && definition(fn.name.to_s)&.location&.start_offset == fn.location.start_offset
      recv = node.receiver
      return if recv.arguments || recv.block || recv.safe_navigation?
      if !recv.receiver
        helper = definition(recv.name.to_s)
        return unless helper && Prism::StatementsNode === helper.body && !helper.parameters
        recv = helper.body.body.last
        while Prism::CallNode === recv && %i[order preload].include?(recv.name) && !recv.block
          recv = recv.receiver
        end
        return unless Prism::CallNode === recv && recv.name == :merge && !recv.block && recv.arguments&.arguments&.one?
        branches = union_queries(helper,recv.arguments.arguments.first) or return
        recv = recv.receiver
      end
      return unless Prism::CallNode === recv && !recv.arguments && !recv.block && Prism::InstanceVariableReadNode === recv.receiver
      variable = recv.receiver.name
      return if nodes(fn).any? { Prism::InstanceVariableWriteNode === _1 && _1.name == variable }
      sources = []
      @ctrl.fetch("callbacks").each_with_index do |cb,index|
        callback = cb["method"] && definition(cb["method"])
        next unless callback
        nodes(callback).grep(Prism::InstanceVariableWriteNode).each do |write|
          next unless write.name == variable
          origins = receiver_from_callback(write.value,callback) or return
          sources << {index:,callback:cb["method"],site:@ctrl["defined"][cb["method"]],origins:}
        end
      end
      owners = sources.map { _1[:origins].first.first }.uniq
      return unless owners.one?
      edge = [owners.first,recv.name.to_s]
      target,keys = @job.edges[edge]
      return unless keys == [] && @job.boot.dig(edge.first,"methods",edge.last,"association")
      return if branches && branches.any? { _1.first != target }
      {type:"::Integer",model:target,keys:,rule: :controller_counts,edge:,variable:,sources:,digest:,branches:,
       assumes:"only observed callback assignments reach this normal return, no later writes or ambient grouping; nil and Array lack the association"}
    end

    def union_queries(fn,expr)
      return unless Prism::OrNode === expr && Prism::CallNode === expr.left && expr.left.name == :reduce &&
        expr.left.arguments&.slice == ":or" && Prism::LocalVariableReadNode === expr.left.receiver
      name = expr.left.receiver.name
      all = nodes(fn)
      writes = @db.single_binding(all,fn,name)
      return unless writes.one? && Prism::LocalVariableWriteNode === writes.first &&
        Prism::ArrayNode === writes.first.value && writes.first.value.elements.empty?
      reads = all.grep(Prism::LocalVariableReadNode).select { _1.name == name && _1 != expr.left.receiver }
      branches = [expr.right]
      reads.each do |read|
        push = all.grep(Prism::CallNode).find { _1.receiver == read }
        return unless push && push.name == :<< && push.arguments&.arguments&.one?
        branches << push.arguments.arguments.first
      end
      branches.map do |branch|
        state = @job.query.resolve(branch,nil)
        return unless state && state.last == []
        [state.first,branch.slice]
      end
    end
  end
end
