require "prism"
require "json"
require "digest"
require "rbs"

# Independently enumerate source slots. Join on the exact definition, never on line number.
class SlotAudit
  def initialize(root, saved, index)
    @sources={}
    @defs={}
    @boot=hash("#{saved}/full/facts.json")
    facts=load_json("#{saved}/full/facts.json")
    @base="#{saved}/full/sig/sigfactory"
    @cache={}
    @parents=ENV.fetch("EVIDENCE_PARENTS","").split(File::PATH_SEPARATOR).to_h { [hash(_1),load_json(_1)] }
    @expected=manifest(@base)
    @linked=nil
    Dir.glob("app/controllers/**/*.rb",base:root).sort.each do |path|
      sha=hash("#{root}/#{path}")
      raise path unless sha==facts.dig("inputs","files",path)
      @sources[path]=sha
      tree=Prism.parse_file("#{root}/#{path}")
      raise path unless tree.success?
      walk(tree.value,path,"")
    end
    @index=unique(load_json(index))
    raise "source/index mismatch" unless @index.keys.sort==@defs.keys.sort
    @signatures={}
    @prior={}
    @stages=[]
    @slots={}
    @index.each do |key,r|
      original=types(@base,key,r)
      @prior[key]=original
      fn=@defs.fetch(key)
      args=fn.parameters&.compact_child_nodes || []
      raise key.inspect unless args.size+1==original.size
      @slots[key]=original.each_with_index.map do |v,i|
        arg=args[i-1] if i>0
        {slot:i,role:arg ? arg.type : :return,parameter:arg&.respond_to?(:name) ? arg.name : nil,
         byte:arg ? arg.location.start_offset : fn.name_loc.start_offset,original:v,events:[]}
      end
    end
  end

  def hash(file) = Digest::SHA256.file(file).hexdigest
  def load_json(file) = JSON.parse(File.binread(file))

  def walk(n,path,owner)
    if Prism::ClassNode===n || Prism::ModuleNode===n
      raw=n.constant_path.slice
      owner=raw.start_with?("::") ? raw : "#{owner}::#{raw}"
    elsif Prism::DefNode===n
      key=[path,@sources.fetch(path),n.name_loc.start_offset,owner,n.name.to_s]
      raise "duplicate AST key" if @defs.key?(key)
      @defs[key]=n
    end
    n.compact_child_nodes.each { walk(_1,path,owner) }
  end

  def unique(rows)
    rows.to_h do |r|
      [r.values_at("path","sha","byte","owner","name"),r]
    end.tap { |m| raise "duplicate slot owner" unless m.size==rows.size }
  end

  def types(dir,key,r)
    file="#{dir}/#{r.fetch('file')}"
    file="#{@base}/#{r['file']}" unless File.file?(file)
    sha=hash(file)
    @signatures[r["file"]]=sha
    decls=@cache[sha] ||= RBS::Parser.parse_signature(File.read(file)).last
    fn=@defs.fetch(key)
    members=decls.flat_map do |c|
      next [] unless c.respond_to?(:members) && c.name.to_s==r["owner"]
      c.members.grep(RBS::AST::Members::MethodDefinition).select { |m| m.name==fn.name && m.kind==(fn.receiver ? :singleton : :instance) }
    end
    raise key.inspect unless members.one? && members.first.overloads.one?
    mt=members.first.overloads.first.method_type
    t=mt.type
    params=fn.parameters
    kinds=[params&.requireds&.size||0,params&.optionals&.size||0,!!params&.rest,params&.posts&.size||0]
    raise "argument shape #{key}" unless kinds==[t.required_positionals.size,t.optional_positionals.size,!!t.rest_positionals,t.trailing_positionals.size]
    kw=(params&.keywords||[]).map do |node|
      entries=Prism::RequiredKeywordParameterNode===node ? t.required_keywords : t.optional_keywords
      entries.fetch(node.name)
    end
    raise "extra keyword" unless kw.size==t.required_keywords.size+t.optional_keywords.size
    values=[*t.required_positionals,*t.optional_positionals,t.rest_positionals,*t.trailing_positionals,*kw,t.rest_keywords].compact
    [t.return_type.to_s,*values.map { _1.type.to_s },*(params&.block ? [mt.block&.location&.source||"untyped"] : [])]
  end

  def known(v) = v!="bot" && !v.include?("untyped") && !v.include?("(?)")

  def manifest(dir)
    Dir.glob("**/*.rbs",base:dir).sort.to_h { [_1,hash("#{dir}/#{_1}")] }
  end

  def assumptions(value)
    case value
    when Hash
      Array(value["assumptions"])+value.values.flat_map { assumptions(_1) }
    when Array
      value.flat_map { assumptions(_1) }
    else []
    end
  end

  def stage(label,dir)
    @linked=nil
    raise "duplicate stage" if @stages.any? { _1[:label]==label }
    rows=unique(load_json(dir+"-slots.json"))
    raise "denominator" unless rows.keys.sort==@defs.keys.sort
    evidence=load_json(dir+".json")
    link=evidence["boot"] ? evidence : @parents.fetch(evidence.fetch("source"))
    raise "boot" unless link["boot"]==@boot && link["verified"]==false
    raise "parent row" if link!=evidence && !link.fetch("changes").include?(evidence.fetch("row"))
    raise "missing parent stage" if evidence["input"] && @stages.none? { _1[:evidence]==evidence["input"] }
    raise "verification status" unless evidence["verified"]==false
    delta=0
    rows.each do |key,r|
      actual=types(dir,key,@index.fetch(key))
      raise "ledger disagreement #{key}" unless actual==r["after"] && r["before"]==@slots[key].map { _1[:original] }
      @prior.fetch(key).zip(actual).each_with_index do |(old,new_type),i|
        next if old==new_type
        raise "existing type changed #{key}" if known(old) || old=="bot"
        delta+=1 if known(new_type)
        @slots[key][i][:events]<<{label:,old:,new_type:}
      end
      @prior[key]=actual
    end
    @latest=manifest(dir)
    @stages<<{label:,evidence:hash(dir+".json"),ledger:hash(dir+"-slots.json"),delta:,
      assumptions:assumptions(evidence).uniq,warning:evidence["warning"],boot_link:evidence["boot"] ? "direct" : evidence["source"],
      manifest:@latest}
  end

  def link_checker(run)
    dirs=Dir.glob("#{run}/check.*").select { File.directory?(_1) }
    raise "ambiguous checker" unless dirs.one?
    dir=dirs.first
    raise "checker RBS mismatch" unless manifest("#{dir}/sig/sigfactory")==@expected.merge(@latest)
    raise "checker source mismatch" unless Dir.glob("app/controllers/**/*.rb",base:dir).sort==@sources.keys &&
      @sources.all? { |path,sha| hash("#{dir}/#{path}")==sha }
    %w[before after].each { |v| raise "checker report mismatch" unless hash("#{dir}/#{v}.json")==hash("#{run}/#{v}.json") }
    a,b=%w[before after].map do |phase|
      files=load_json("#{run}/#{phase}.json").fetch("files")
      diagnostics=files.flat_map { |f| f.fetch("diagnostics").map { |d| [f["path"],d["start"],d["code"],d["header"]] } }
      calls=files.flat_map { |f| Array(f["calls"]).map { |c| [[f["path"],c["start"],c["end"],c["method_name"]],c] } }
      raise "duplicate call" unless calls.size==calls.to_h.size
      [diagnostics.tally,calls.to_h]
    end
    raise "diagnostic drift" unless a.first==b.first
    raise "call drift" unless a.last.size==b.last.size && a.last.all? do |k,c|
      d=b.last.fetch(k)
      c["kind"]!="typed" || (d["kind"]=="typed" && c["method_decls"]==d["method_decls"])
    end
    steep=load_json("#{run}/steep.json")
    raw=load_json("#{run}/negative.json")
    raise "Steep drift" unless steep["old"].tally==steep["now"].tally && steep["lost"].empty?
    raise "negative controls" unless raw.any? && raw.all?(&:last) && steep["rejected"]==raw.size
    @linked={scope:"isolated controller checks, not product verification",scarp:a.first.values.sum,steep:steep["old"].size,calls:a.last.size,negative:raw.size,
      files:%w[after before steep negative].to_h { [_1,hash("#{run}/#{_1}.json")] }}
  end

  def report
    totals=Hash.new(0)
    records=@slots.map do |key,slots|
      values=@prior.fetch(key)
      slots.zip(values).each do |s,v|
        s[:type]=v
        s[:state]=if v=="bot" then "exception_only"
        elsif !known(v) then "unresolved"
        elsif s[:events].empty? then "existing"
        else "conditional" end
        totals[s[:state]]+=1
      end
      {key:,kind:@defs[key].receiver ? "singleton" : "instance",signature:@signatures[@index[key]["file"]],slots:}
    end
    raise unless totals["conditional"]==@stages.sum { _1[:delta] }
    {boot:@boot,checker:@linked,verified:false,definitions:records.size,slots:totals.values.sum,totals:,stages:@stages,records:,
     note:"Stage attribution records when an RBS slot changed. Invalidate by recomputing the affected stage and downstream stages. It does not certify evidence sufficiency."}
  end
end
if $PROGRAM_NAME==__FILE__
  root,saved,index,out,*stages=ARGV
  raise if stages.empty? || File.exist?(out)
  audit=SlotAudit.new(root,saved,index)
  stages.each { |pair| audit.stage(*pair.split("=",2)) }
  audit.link_checker(ENV["CHECK_RUN"]) if ENV["CHECK_RUN"]
  result=audit.report
  p result.slice(:definitions,:slots,:totals)
  p result[:stages].map { [_1[:label],_1[:delta]] }
  File.write(out,JSON.pretty_generate(result))
end
