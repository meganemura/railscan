# frozen_string_literal: true
require_relative "model_cycle"
require_relative "constructor_partition"
require_relative "rescue_normal"
require_relative "enqueue_exit"
require_relative "constructor_branches"
require_relative "singleton_constructor"
require_relative "singleton_projection"
require_relative "fresh_tuple"
require_relative "record_slice"
require_relative "record_tail"
require_relative "omitted_defaults"
require_relative "default_storage"
require_relative "open_normal"
require_relative "group_tap"
require_relative "group_lookup"
require_relative "group_storage"
require_relative "group_read"
require_relative "group_projection"
require_relative "assignment_exit"
require_relative "chain_exit"
require_relative "normal_scc"
require_relative "write_identity"
require_relative "poly_scc"
require_relative "poly_call"
require_relative "write_bound"
require_relative "hash_bound"
require_relative "merge_domains"
require_relative "delivery_preview"
require_relative "field_exit"
require_relative "delivery_self"
require_relative "class_inputs"
require_relative "yield_cycle"
require_relative "relation_exit"
require_relative "job_inventory"
require_relative "delivery_positions"
require_relative "job_forward"
require_relative "job_constructor"
require_relative "array_reader"
require_relative "projection_inputs"
require_relative "public_projection"
require_relative "nullable_reader"
require_relative "option_domain"
require_relative "controller_page"
require_relative "identity_exit"
require_relative "parameter_union"
require_relative "rest_job"
require_relative "job_recursive_exits" if ENV["JOB_EXIT"] == "graph"
require_relative "job_keywords"
require_relative "delivery_callbacks"
require_relative "delivery_boot"
require_relative "task_deliveries"
require "fileutils"
require "tmpdir"

# Accept only the explicit framework boundary, independent of results.json.
# Parent diagnostics remain visible. No assumption that observed sends
# exhaust external or historical producers outside the conditional scenario.
class DeliveryState
  attr_reader :rows,:jobs,:parent,:models,:facts,:base
  def initialize(root,controllers:false,prior:nil,rest:ENV["REST_JOB"] == "1")
    @root = root
    @base = prior || "#{root}/sig/sigfactory"
    @facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
    manifest = facts.fetch("inputs").fetch("files")
    paths = Dir.glob("#{root}/app/**/*.rb").map { _1.delete_prefix("#{root}/") }.sort
    raise "application population mismatch" unless manifest.keys.grep(%r{\Aapp/.*\.rb\z}).sort == paths
    paths.each { |path| raise "stale #{path}" unless Digest::SHA256.file("#{root}/#{path}").hexdigest == manifest.fetch(path) }
    @storage = DeliveryPositions.declarations(base)
    @rows = Inventory.measure(root,base)
    @models = facts.fetch("models").map { "::#{_1.fetch('name')}" }
    @spaces = facts.fetch("namespaces").group_by { _1["name"] }
    if controllers
      @signatures = Inventory.index(base)
      @jobs = {}
      return
    end
    callbacks = DeliveryCallbacks.new(root)
    signatures = @signatures = Inventory.index(base)
    @tasks = TaskDeliveries.inventory(root).map do |row|
      if ENV["TASK_SCALARS"] == "1" && row[:keywords]
        values = row[:origins].transform_values { TaskScalars.resolve(_1,facts.fetch("models")) }.compact
        row = row.merge(keywords:row[:keywords].merge(values.transform_values { _1[:domain] }),scalars:values)
      end
      row.merge(proof:TaskDeliveries.resolve(row,facts,signatures))
    end
    @parent = signatures[["::ActiveJob::Execution",:instance,:perform]].map { _1.last.location.source }
    base_sig = "#{base}/active_job/base.rbs"
    valid = File.file?(base_sig) && File.read(base_sig).lines.map(&:strip).include?("include ::ActiveJob::Execution") && parent.size == 1 && parent.first.match?(/\Adef perform: \(\*untyped\).* -> untyped\z/)
    @jobs = {}
    return unless valid
    rows.each do |r|
      owner,kind,name = r[:key]
      next unless kind == :instance && name == :perform && r[:member] && !r[:block]
      chain = []
      cursor = owner.delete_prefix("::")
      until cursor == "ActiveJob::Base"
        entries = @spaces[cursor]
        break unless entries&.size == 1 && !chain.include?(cursor)
        ns = entries.first
        defs = ns.fetch("defined_methods").select { _1["name"] == "perform" && !_1["singleton"] }
        if chain.empty?
          next_params = r[:node].parameters&.compact_child_nodes || []
          kinds = {required_parameter_node:"req",required_keyword_parameter_node:"keyreq",optional_keyword_parameter_node:"key"}
          kinds[:rest_parameter_node] = "rest" if rest
          break unless next_params.all? { kinds.key?(_1.type) }
          break unless defs.size == 1 && defs.first["parameters"] == next_params.map { [kinds[_1.type],_1.name.to_s] }
        elsif !defs.empty?
          break
        end
        chain << cursor
        cursor = ns["superclass"]
      end
      next unless cursor == "ActiveJob::Base"
      rule = callbacks.identify(chain)
      if (model = rule[:model])
        methods = signatures[[model,:singleton,:find]]
        contracts = methods.flat_map { _1.last.overloads.map { |o| o.method_type.location.source } }
        rule[:lookup] = contracts
        scalar = methods.size == 1 && methods.first.last.overloads.any? do |overload|
          mt = overload.method_type
          f = mt.type
          next unless !mt.block && f.required_positionals.size == 1 && f.required_keywords.empty? &&
            f.trailing_positionals.empty? && f.return_type.to_s == model
          input = f.required_positionals.first.type
          (RBS::Types::Union === input ? input.types : [input]).any? { %w[untyped ::Integer].include?(_1.to_s) }
        end
        rule[:blocked] = "missing scalar find contract" unless scalar
      end
      jobs[owner] = {row:r,chain:chain+[cursor],rule:}
    end
  end

  def no_task_for?(owner)
    @tasks.none? { !_1[:job] || "::#{_1[:job]}" == owner }
  end

  def render(dir,state)
    FileUtils.cp_r(base,dir)
    WriteBound.render(dir,state)
    HashBound.render(dir,state)
    edits = Hash.new { |h,k| h[k] = [] }
    rows.each do |r|
      next unless r[:member]
      owner,kind,name = r[:key]
      if (tuple = state[[owner,:fresh_tuple,[kind,name]]])
        loc = r[:member].overloads.first.method_type.type.return_type.location
        edits[r[:file]] << [loc,tuple,:fresh]
      end
      if kind == :singleton
        r[:member].overloads.first.method_type.type.required_positionals.each_with_index do |arg,i|
          type = state[[owner,:class_arg,[name,i]]]
          if i.zero? && (bound = state[[owner,:tuple_bound,name]])
            raise unless type == bound
            edits[r[:file]] << [r[:member].overloads.first.method_type.location,"[Item < (#{bound})] ",:insert]
            type = "Item"
          end
          edits[r[:file]] << [arg.type.location,type] if type
        end
      end
      next unless kind == :instance
      f = r[:member].overloads.first.method_type.type
      if ENV["GENERIC_IDENTITY"] == "1" && (domain = state[[owner,:domain,name]])
        edits[r[:file]] << [r[:member].overloads.first.method_type.location,"[Input < #{domain}] ",:insert]
      end
      if ENV["SPLIT_IDENTITY"] == "1" && ENV["CONTEXT_IDENTITY"] == "1"
        t = state[[owner,:positional,[name,0]]]
        if t && t == state[[owner,:return,name]] && (base_type = t[/\A\((::[\w:]+) \| nil\)\z/,1]) && IdentityExit.exits(r[:node])
          mt = r[:member].overloads.first.method_type
          narrow = mt.location.source.dup
          [f.return_type.location,f.required_positionals.first.type.location].each do |loc|
            narrow[(loc.start_pos-mt.location.start_pos)...(loc.end_pos-mt.location.start_pos)] = base_type
          end
          edits[r[:file]] << [mt.location,"#{narrow} | ",:insert]
        end
      end
      f.required_positionals.each_with_index do |arg,i|
        t = state[[owner,:positional,[name,i]]]
        edits[r[:file]] << [arg.type.location,t] if t
      end
      if (rest = state[[owner,:rest,name]])
        edits[r[:file]] << [f.rest_positionals.type.location,rest]
      end
      if (bound = state[[owner,:write_bound,name]] || state[[owner,:hash_bound,name]])
        variable,limit = WriteBound.signature(bound)
        edits[r[:file]] << [r[:member].overloads.first.method_type.location,"[Input < #{limit}] ",:insert]
        edits[r[:file]] << [f.required_positionals.first.type.location,variable]
        edits[r[:file]] << [f.return_type.location,variable]
      end
      if (output = state[[owner,:parametric,name]])
        edits[r[:file]] << [r[:member].overloads.first.method_type.location,"[Input] ",:insert]
        edits[r[:file]] << [f.required_positionals.first.type.location,"Input"]
        edits[r[:file]] << [f.return_type.location,output]
      end
      if (var = state[[owner,:identity,name]])
        edits[r[:file]] << [r[:member].overloads.first.method_type.location,"[#{var}#{ENV["IDENTITY_BOUND"] == "1" ? " < ::Object" : ""}] ",:insert]
        edits[r[:file]] << [f.required_positionals.first.type.location,ENV["IDENTITY_NULLABLE"] == "1" ? "#{var}?" : var]
        edits[r[:file]] << [f.return_type.location,ENV["IDENTITY_BOUND"] == "1" ? "#{var}?" : var]
      end
      f.required_keywords.each do |key,slot|
        t = state[[owner,:projection,[name,key]]]
        edits[r[:file]] << [slot.type.location,t] if t
      end
      if name == :initialize
        f.optional_keywords.each do |kw,slot|
          t = state[[owner,:default_keyword,kw]]
          edits[r[:file]] << [slot.type.location,t] if t
        end
      end
      if name == :initialize && state.key?([owner,:constructor,0])
        f.required_positionals.each_with_index do |slot,i|
          t = state[[owner,:constructor,i]]
          edits[r[:file]] << [slot.type.location,t] if t
        end
      end
      if name == :perform
        slots = f.required_positionals + f.required_keywords.values + f.optional_keywords.values
        slots.each_with_index do |p,i|
          next unless (type = state[[owner,:arg,i]])
          edits[r[:file]] << [p.type.location,type]
        end
      end
      if (type = state[[owner,:forward,name]])
        edits[r[:file]] << [f.required_positionals.fetch(0).type.location,type]
      end
      if (type = state[[owner,:return,name]])
        edits[r[:file]] << [f.return_type.location,type]
      end
    end
    state.each do |(owner,kind,name),type|
      if kind == :reader
        path,method = @signatures.fetch([owner,:instance,name]).first
        edits[path] << [method.overloads.first.method_type.type.return_type.location,type]
      end
      next unless kind == :ivar
      r = jobs.dig(owner,:row) || rows.find { _1[:key] == [owner,:instance,:initialize] }
      r ||= rows.find { _1[:key].take(2) == [owner,:instance] && _1[:member] }
      edits[r[:file]] << [r[:member].location,"#{name}: #{type}\n  ",:insert]
    end
    edits.each do |file,list|
      path = "#{dir}/#{file}"
      text = File.read(path)
      list.sort_by { |loc,*| loc.start_pos }.reverse_each do |loc,type,insert|
        if insert == :fresh
          range = loc.start_pos...loc.end_pos
          raise unless ["::Array[untyped]","untyped"].include?(text[range])
          text[range] = type
        elsif insert
          raise if text.match?(/^\s*#{Regexp.escape(type.split(':').first)}:/)
          text.insert(loc.start_pos,type)
        else
          raise unless text[loc.start_pos...loc.end_pos] == "untyped"
          text[loc.start_pos...loc.end_pos] = "(#{type})"
        end
      end
      RBS::Parser.parse_signature(text)
      File.write(path,text)
    end
  end
end

class DeliveryState
  # A simple call chain can raise, but on normal continuation cannot
  # rebind a local under standard dispatch without binding access.
  def stable_input?(node)
    case node
    when Prism::LocalVariableReadNode, Prism::ConstantReadNode then true
    when Prism::CallNode
      !node.arguments && !node.block && !node.safe_navigation? && stable_input?(node.receiver)
    else false
    end
  end

  def readers(fields,positions,bodies)
    NullableReader.solve(@root,rows,@spaces,@signatures,fields,positions,bodies)
  end

  # Keep only input indexes. All values derived from checker results are rebuilt.
  def job_view(rest)
    return DeliveryState.new(@root,rest:) unless ENV["REUSE_JOBS"] == "1"
    digest = Digest::SHA256.new
    Dir.glob("#{@root}/**/*",File::FNM_DOTMATCH).sort.each do |path|
      next unless File.file?(path)
      digest << path << "\0" << Digest::SHA256.file(path).digest
    end
    @view_digest ||= digest.hexdigest
    raise "changed input during inference" unless @view_digest == digest.hexdigest
    @job_views ||= {}
    @job_views[rest] ||= DeliveryState.new(@root,rest:)
  end

  def parameter_union(positions,calls,initial:false,bodies:[])
    updates,proof = ParameterUnion.solve(rows,positions,calls,@spaces,@storage,facts.fetch("models"),RelationCount.load_boot(@root))
    MergeDomains.add(updates,proof,OpenNormal.solve(rows,positions),:open_normal) if ENV["OPEN_NORMAL"] == "1"
    MergeDomains.add(updates,proof,RecordSlice.solve(@root,rows,positions),:record_slice) if ENV["RECORD_SLICE"] == "after"
    MergeDomains.add(updates,proof,RecordTail.close(rows,RecordSlice.solve(@root,rows,positions)),:record_tail) if ENV["RECORD_SLICE"] == "tail"
    MergeDomains.add(updates,proof,ConstructorBranches.solve(rows,positions),:branches) if ENV["CONSTRUCTOR_BRANCHES"] == "1"
    MergeDomains.add(updates,proof,RescueNormal.solve(rows,positions),:rescue_normal) if ENV["RESCUE_NORMAL"] == "after"
    MergeDomains.add(updates,proof,IdentityExit.contextual(rows,positions),:contextual) if ENV["CONTEXT_IDENTITY"] == "1"
    ModelCycle.solve(rows,positions,models,updates,proof) if ENV["MODEL_CYCLE"] == "1"
    preview = @signatures if initial && ENV["PREVIEW_RELATION"] == "1"
    RelationExit.solve(rows,positions,updates,proof,preview) if ENV["RELATION_EXIT"] == "1"
    YieldCycle.solve(rows,@spaces,positions,models,@signatures,updates,proof) if ENV["YIELD_CYCLE"] == "1"
    if ENV["CLASS_INPUTS"] == "1"
      delivery = {}
      if ENV["CLASS_JOB"] == "1"
        entries = calls.select { %w[perform perform_later perform_now perform_all_later].include?(_1.name) }
        entries = entries.map { DeliverySelf.resolve(_1,rows,models,positions,proof) } if ENV["DELIVERY_SELF"] == "1"
        flow = job_view(false)
        joint = ENV["JOINT_DELIVERY"] == "1"
        delivery,origins = flow.solve(entries,bodies,joint ? "state" : "args",positions)
        if joint && initial && ENV["DELIVERY_PREVIEW"] == "1"
          delivery,origins = DeliveryPreview.close(flow,entries,positions,delivery,origins,proof)
        end
        if joint
          delivery.each do |key,type|
            raise "conflicting delivery proposal" if updates.key?(key) && updates[key] != type
            updates[key] = type
          end
        end
        proof << {deliveries:origins,requires:"closed historical and external ActiveJob deliveries, ordinary GlobalID and callbacks"}
      end
      if ENV["MERGE_REST"] == "1"
        batch = job_view(true)
        MergeDomains.add(updates,proof,EnqueueExit.solve(rows,positions,calls,batch.jobs),:enqueue) if ENV["ENQUEUE_EXIT"] == "1"
        result = RestJob.solve(batch,calls,bodies,positions,forward:true)
        MergeDomains.add(updates,proof,result,:batch)
        if ENV["RESCUE_FORWARD"] == "1"
          batch.jobs.each_key do |owner|
            next unless updates.key?([owner,:rest,:perform])
            local = rows.select { _1[:key].take(2) == [owner,:instance] }
            chain = {owner:,requires:"single-expression normal delegation; recompute after any dispatch or seed change"}
            RestExitClosure.propagate(owner,local,positions,updates,chain)
            proof << chain if chain[:closure]
          end
        end
      end
      ClassInputs.solve(rows,models,positions,updates,proof,delivery)
      MergeDomains.add(updates,proof,FreshTuple.solve(rows,positions,updates),:fresh) if ENV["FRESH_TUPLE"] == "1"
      if ENV["PARTITION_NEW"] == "1"
        news = calls.select { _1.name == "new" }
        hosts = ConstructorPartition.solve(@root,rows,news,proof)
        if hosts
          values,origins = constructors(news,[])
          values.delete_if { |(owner,_,_),_| hosts.include?(owner.delete_prefix("::")) }
          MergeDomains.add(updates,proof,[values,origins],:constructors)
          MergeDomains.add(updates,proof,SingletonConstructor.solve(rows,news,hosts,@spaces,@storage),:singleton_constructor) if ENV["SINGLETON_CTOR"] == "1"
          MergeDomains.add(updates,proof,OmittedDefaults.solve(rows,news,hosts,@spaces),:omitted) if ENV["OMITTED"] == "1"
          MergeDomains.add(updates,proof,DefaultStorage.solve(@root,rows,@spaces,@storage,updates),:default_storage) if ENV["DEFAULT_STORAGE"] == "1"
          MergeDomains.add(updates,proof,SingletonProjection.solve(@root,rows,positions,updates,@spaces),:singleton_projection) if ENV["SINGLETON_PROJECTION"] == "1"
        end
      end
      FieldExit.solve(rows,@spaces,updates,proof) if ENV["FIELD_EXIT"] == "1"
    end
    MergeDomains.add(updates,proof,GroupTap.solve(rows,facts.fetch("models"),positions,ENV["GROUP_DECODER"] == "1" ? updates : {}),:group_tap) if ENV["GROUP_TAP"] == "after"
    MergeDomains.add(updates,proof,GroupLookup.solve(rows,positions,updates,proof.last),:group_lookup) if ENV["GROUP_LOOKUP"] == "after" && proof.last&.dig(:group) == :group_tap
    MergeDomains.add(updates,proof,GroupStorage.solve(@root,rows,@spaces,@storage,positions,updates,proof.reverse.find { _1[:group] == :group_tap },ENV["GROUP_FACTORY"] == "after" ? facts.fetch("models") : []),:group_storage) if ENV["GROUP_STORAGE"] == "after"
    MergeDomains.add(updates,proof,GroupRead.solve(rows,positions,updates,proof.last),:group_read) if ENV["GROUP_READ"] == "after"
    if ENV["GROUP_PROJECTION"] == "after"
      tap = proof.reverse.find { _1[:group] == :group_tap }
      MergeDomains.add(updates,proof,GroupProjection.solve(@root,rows,@spaces,@storage,positions,updates,tap,facts.fetch("models"),join:ENV["GROUP_JOIN"] == "after"),:group_projection)
      MergeDomains.add(updates,proof,AssignmentExit.solve(rows,proof.last),:assignment_exit) if ENV["ASSIGNMENT_EXIT"] == "after"
      MergeDomains.add(updates,proof,AssignmentExit.direct(rows,positions,updates,tap),:direct_exit) if ENV["DIRECT_EXIT"] == "after"
      MergeDomains.add(updates,proof,ChainExit.solve(rows,positions,facts.fetch("models"),@signatures,updates),:chain_exit) if ENV["CHAIN_EXIT"] == "after"
      MergeDomains.add(updates,proof,NormalScc.solve(rows,positions,updates,proof.last),:normal_scc) if ENV["NORMAL_SCC"] == "after"
      MergeDomains.add(updates,proof,WriteIdentity.solve(rows,@storage,updates),:write_identity) if ENV["WRITE_IDENTITY"] == "after"
      MergeDomains.add(updates,proof,PolyScc.solve(rows,positions,@storage,updates),:poly_scc) if ENV["POLY_SCC"] == "after"
      MergeDomains.add(updates,proof,PolyCall.solve(rows,positions,updates,proof.last),:poly_call) if ENV["POLY_CALL"] == "after"
      MergeDomains.add(updates,proof,WriteBound.solve(rows,updates),:write_bound) if %w[after intersection].include?(ENV["WRITE_BOUND"])
      MergeDomains.add(updates,proof,HashBound.solve(rows,@storage,positions,updates),:hash_bound) if ENV["HASH_BOUND"] == "after"
    end
    if ENV["MERGE_DOMAINS"] == "1"
      MergeDomains.add(updates,proof,ControllerPage.solve(rows,@spaces,@storage,positions),:page)
      MergeDomains.add(updates,proof,option_domains(positions,[]),:options)
    end
    [updates,proof]
  end

  def option_domains(positions,bodies)
    OptionDomain.solve(@root,rows,@spaces,@storage,@signatures,positions,bodies)
  end

  def contexts(positions)
    PublicProjection.solve(rows,@spaces,facts.fetch("models"),@signatures,positions)
  end

  def projected(positions,bodies)
    ProjectionInputs.solve(rows,@spaces,facts.fetch("models"),positions,bodies)
  end

  def yield_inputs(fields,positions,bodies)
    ArrayReader.solve(@root,rows,@spaces,fields,positions,bodies)
  end

  def constructors(calls,bodies)
    JobConstructor.derive(rows,@spaces,models,@storage,calls,bodies,facts,@signatures)
  end

  def solve(calls,bodies,mode,positions,snapshot: nil)
    proposals = {}
    evidence = []
    jobs.each do |owner,job|
      r = job[:row]
      params = r[:node].parameters&.compact_child_nodes || []
      incoming = calls.select { _1.receiver_type == "singleton(#{owner})" }
      open = calls.any? { _1.name == "perform_all_later" || !_1.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/) }
      domains = DeliveryKeywords.derive(params,incoming,models)
      next if params.any? { |p| Prism::RequiredKeywordParameterNode === p || Prism::OptionalKeywordParameterNode === p } &&
        params.reject { Prism::RequiredParameterNode === _1 }.map(&:name) !=
        (r[:member].overloads.first.method_type.type.required_keywords.keys + r[:member].overloads.first.method_type.type.optional_keywords.keys)
      rule = job[:rule]
      tasks = @tasks.select { !_1[:job] || "::#{_1[:job]}" == owner }
      unless tasks.empty?
        domains = mode == "task_hold" ? Array.new(params.size) : TaskDeliveries.merge(params,tasks,domains,incoming)
      end
      if snapshot && (failure = DeliveryBoot.check(snapshot,owner,rule,tasks))
        rule = rule.merge(blocked:failure)
      end
      entry = domains
      domains = if mode == "hold" && !rule[:identity]
                  Array.new(params.size)
                else
                  DeliveryCallbacks.apply(rule,entry,models)
                end
      domains.each_with_index do |type,i|
        next if mode == "open" || open || !type || r[:types][i] != "untyped"
        proposals[[owner,:arg,i]] = type
      end
      evidence << {owner:,chain:job[:chain],rule:,tasks:,entry:,domains:,path:r[:path],sha:r[:sha],site:r[:site],open:,incoming:incoming.map(&:to_h)}
      local = rows.select { _1[:key].first == owner && _1[:key][1] == :instance }
      if ENV["JOB_FORWARD"] == "1"
        space = @spaces.fetch(owner.delete_prefix("::"),[])
        inputs,edges = JobForward.solve(owner,local,space.one? && space.first,positions,proposals[[owner,:arg,0]])
        inputs.each { |name,t| proposals[[owner,:forward,name]] = t }
        evidence << {owner:,inputs:,edges:,requires:"private dispatch closed, no reflective callers, no captured rebinding"}
      end
      # A helper may run before perform. Unwritten storage reads as nil.
      body = r[:node].body
      if mode != "args" && Prism::StatementsNode === body
        prefix = []
        body.body.each do |write|
          break unless Prism::InstanceVariableWriteNode === write
          break unless prefix.empty? || ENV["JOB_PREFIX"] == "prefix"
          prefix << write.slice
          break unless stable_input?(write.value)
          next unless @storage[[owner,:instance,write.name]].empty?
          rhs = write.value
          next unless Prism::LocalVariableReadNode === rhs && (i = params.index { _1.name == rhs.name })
          next unless (type = proposals[[owner,:arg,i]])
          accesses = local.flat_map do |method|
            nodes = [method[:node]]
            nodes.each { nodes.concat(_1.compact_child_nodes) }
            nodes.select { |n| n.respond_to?(:name) && n.name == write.name && !(Prism::InstanceVariableReadNode === n) }
          end
          next unless accesses == [write]
          proposals[[owner,:ivar,write.name]] = "(#{type})?"
          evidence << {owner:,ivar:write.name,from:i,prefix:prefix.dup,line:write.location.start_line,initial:"nil"}
        end
      end
      if ENV["JOB_EXIT"] == "graph" && ENV["JOB_FORWARD"] == "1"
        results,traces = JobRecursiveExits.solve(local,positions,inputs.keys)
        evidence << {owner:,results:,traces:,requires:"standard Kernel.raise, standard control flow"}
        results.each do |name,type|
          m = local.find { _1[:key].last == name }
          proposals[[owner,:return,name]] = type if m[:types].last == "untyped"
        end
      end
      local.each do |m|
        next if ENV["JOB_EXIT"] == "graph" && proposals.key?([owner,:forward,m[:key].last])
        name = m[:key].last
        next unless m[:types]&.last == "untyped" && (name == :perform || m[:params].empty? || proposals.key?([owner,:forward,name]))
        # Keep the all-writer storage proof and spelling for direct ivar reads.
        if ENV["NORMAL_STORAGE"] == "1"
          expr = m[:node].body
          next if Prism::StatementsNode === expr && expr.body.one? && Prism::InstanceVariableReadNode === expr.body.first
        end
        hits = bodies.select { _1.owner == owner && !_1.singleton && _1.name == name.to_s && _1.path == m[:path] && _1.line == m[:site].first }
        next unless hits.size == 1 && hits.first.returns.empty?
        value = hits.first.body.to_s
        next unless value.match?(/\A(?:bool|::[\w:]+|\(::[\w:]+ \| nil\)|::Array\[::[\w:]+\])\z/) && Inventory.concrete?(value)
        next unless RBS::Parser.parse_type(value)
        proposals[[owner,:return,name]] = value
        evidence << {owner:,name:,source:m[:sha],site:m[:site],body:hits.first.to_h}
      end
    end
    [proposals,evidence]
  end
end

if $PROGRAM_NAME == __FILE__
  root,out,mode = ARGV
  raise unless %w[args state rest_batch open hold task_hold control controllers combined identities parameters].include?(mode)
  root = File.realpath(root)
  Dir.mkdir(out)
  isolated = %w[control controllers combined identities parameters].include?(mode)
  flow = DeliveryState.new(root,controllers:isolated)
  libs = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded
  boot_path = ENV["DELIVERY_SNAPSHOT"]
  if boot_path
    snapshot = JSON.parse(File.read(boot_path),symbolize_names:true).transform_values { _1.transform_keys(&:to_s) }
    boot_sha = Digest::SHA256.file(boot_path).hexdigest
  end
  state = {}
  seen = []
  loop do
    raise "cycle" if seen.include?(state) || seen.size > 24
    seen << state
    dir = "#{out}/#{seen.size-1}"
    Dir.mkdir(dir)
    flow.render("#{dir}/sig",state)
    report = Dir.mktmpdir do |copy|
      ((isolated || mode == "rest_batch") ? %w[app test extras lib Steepfile] : %w[app test Steepfile]).each { FileUtils.cp_r("#{root}/#{_1}",copy) if File.exist?("#{root}/#{_1}") }
      Dir.mkdir("#{copy}/sig")
      FileUtils.cp_r("#{dir}/sig","#{copy}/sig/sigfactory")
      if isolated || mode == "rest_batch"
        Dir.children("#{root}/sig").each do |entry|
          FileUtils.cp_r("#{root}/sig/#{entry}","#{copy}/sig") unless entry == "sigfactory"
        end
      end
      project = Sigfactory::Project.open(copy)
      project.reading(libs)
      notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
      paths = project.checked_files
      missing = flow.rows.map { _1[:path] }.uniq - paths
      raise "missing source" unless missing.empty?
      positions = project.call_files(paths).flat_map do |file|
        raise unless file["status"] == "typed"
        file["calls"].map { [[file["path"],*_1.values_at("start","end","method_name")],*_1.values_at("kind","method_decls","return_type")] }
      end
      raise unless project.failed.empty?
      if mode == "rest_batch"
        updated,evidence = RestJob.solve(flow,project.calls(paths),project.results(paths),positions,forward:ENV["REST_PUBLIC"] == "1")
      elsif isolated
        updated,evidence = mode == "control" ? [{},[]] : flow.controller_fields(positions)
        updated,evidence = flow.parameter_union(positions,project.calls(paths),initial:seen.one?,bodies:ENV["NORMAL_JOBS"] == "1" ? project.results(paths) : []) if mode == "parameters"
        if mode == "identities"
          updated,evidence = ENV["IDENTITY_PROJECT"] == "1" ? IdentityExit.project(flow.rows,positions) : IdentityExit.solve(flow.rows)
        end
        if mode == "combined"
          alternatives = [updated]
          [flow.option_domains(positions,project.results(paths)),flow.contexts(positions)].each do |values,proof|
            alternatives << values
            evidence.concat(proof)
          end
          updated = {}
          alternatives.flat_map(&:keys).uniq.each do |key|
            values = alternatives.filter_map { _1[key] }.uniq
            if values.size == 1
              updated[key] = values.first
            else
              evidence << {key:,values:,held:"conflicting conditional proposals"}
            end
          end
        end
      else
        all_calls = project.calls(paths)
        calls = all_calls.select { %w[perform perform_later perform_now perform_all_later].include?(_1.name) }
        bodies = project.results(paths)
        updated,evidence = flow.solve(calls,bodies,mode,positions,snapshot:)
        if ENV["JOB_CTOR"] == "on" && mode != "open"
          fields,proofs = flow.constructors(all_calls.select { _1.name == "new" },bodies)
          updated.merge!(fields)
          evidence.concat(proofs)
          if %w[1 probe].include?(ENV["NULLABLE_READER"])
            readers,origins = flow.readers(fields,positions,bodies)
            updated.merge!(readers)
            evidence.concat(origins)
          end
          if ENV["CTOR_READER"] == "1"
            propagation,witnesses = flow.yield_inputs(fields,positions,bodies)
            updated.merge!(propagation)
            evidence.concat(witnesses)
          end
        end
        if ENV["PROJECTION"] == "1" && mode != "open"
          relations,witnesses = flow.projected(positions,bodies)
          updated.merge!(relations)
          evidence.concat(witnesses)
        end
        if ENV["PUBLIC_CONTEXT"] == "1" && mode != "open"
          contexts,witnesses = flow.contexts(positions)
          updated.merge!(contexts)
          evidence.concat(witnesses)
        end
        if ENV["OPTION_DOMAIN"] == "1" && mode != "open"
          options,origins = flow.option_domains(positions,bodies)
          updated.merge!(options)
          evidence.concat(origins)
        end
        if ENV["CONTROLLER_PAGE"] == "1" && mode != "open"
          values,proof = flow.controller_fields(positions)
          updated.merge!(values)
          evidence.concat(proof)
        end
      end
      checked = paths.sort.to_h { |p| [p,Digest::SHA256.file(File.join(copy,p)).hexdigest] } if isolated
      summary = Inventory.summary(Inventory.measure(root,"#{dir}/sig"))
      p [seen.size,summary,positions.count { _1[1] == "typed" },notes.size,updated]
      {checker:project.class.name,notes:,positions:,summary:,evidence:,state:state.to_a,updated:updated.to_a,
       facts_sha:Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest,
       sources:flow.rows.to_h { [_1[:path],_1[:sha]] }, parent:flow.parent,mode:,boot_sha:,verified:false,requires:isolated ? ["ordinary controllers, all writes visible, no overriding or hidden mutation"] : ["stable ActiveJob dispatch, closed historical and external delivery contract",
       "complete task inventory, unchanged scope and iteration binding, normal find_each over persisted rows, standard scalar find, callback continuation once, observers preserve arguments, no hidden callbacks, all storage writes visible, no alias writes, no binding or captured local mutation, standard GlobalID serialization and typed body contracts"],
       **(isolated ? {checked:checked} : {}),
       revoke:"replay from original RBS on any source, facts, producer, contract or checker change"}
    end
    File.write("#{dir}/report.json",JSON.pretty_generate(report))
    next_state = report[:updated].to_h
    break if state == next_state
    state = next_state
  end
end
