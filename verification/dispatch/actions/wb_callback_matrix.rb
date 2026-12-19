require "json"
require "digest"
require "prism"
module CallbackMatrix
  def self.build(facts,root,hold=[])
    sources={}
    routes=facts.fetch("routes").group_by{|r|[r["controller"],r["action"]]}
    facts.fetch("controllers").flat_map do |c|
      owner=c.fetch("name")
      chain=c.fetch("callbacks")
      c.fetch("actions").flat_map do |action|
        prefix=[]
        route=routes.fetch([owner,action],[]).size
        chain.each_with_index.map do |cb,index|
          name=cb.fetch("method")
          key="#{owner}##{name}"
          deps=["#{owner}.chain","#{owner}.action_name"]
          active=!deps.intersect?(hold)
          excluded=active && ((cb["only"] && !cb["only"].include?(action)) || cb.fetch("except").include?(action))
          reason=if !active
            "unknown_chain"
          elsif excluded
            "action_filter"
          elsif !name
            "opaque"
          elsif hold.include?(key)
            "lookup_changed"
          elsif !(loc=c.fetch("defined")[name])
            "outside_index"
          else
            file=loc.fetch("path")
            defs=sources[file] ||= begin
              src=File.binread(File.join(root,file))
              raise unless Digest::SHA256.hexdigest(src)==facts["inputs"]["files"].fetch(file)
              tree=Prism.parse(src)
              raise unless tree.success?
              entries=[]
              tree.value.breadth_first_search do |node|
                if Prism::DefNode===node && !node.receiver
                  entries<<[node.name.to_s,node.location.start_line,node.location.start_offset,node.location.end_offset]
                end
                false
              end
              entries
            end
            hits=defs.select{|m,l,*|m==name && l==loc["line"]}
            hits.one? ? "candidate" : "not_unique_def"
          end
          row={owner:,action:,index:,name:,route_count:route,reason:,conditional:cb["conditional"],
            prior:prefix.dup,predicate_prefix:index,lookup:key,filters:deps,only:cb["only"],except:cb["except"]}
          if reason=="candidate"
            row[:target]=[file,*hits.first.last(2)]
            row[:digest]=facts["inputs"]["files"][file]
          end
          prefix<<index unless excluded
          row
        end
      end
    end
  end
end
if $PROGRAM_NAME==__FILE__
  root,full,out=ARGV
  boot=Digest::SHA256.file(full+"/facts.json").hexdigest
  raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
  f=JSON.parse(File.read(full+"/facts.json"))
  hold=ENV.fetch("HOLD","").split(",")
  rows=CallbackMatrix.build(f,root,hold)
  p [rows.size,rows.map{|r|r[:reason]}.tally,rows.count{|r|r[:route_count]>0}]
  File.write(out,JSON.generate({rows:,boot:,hold:,verified:false,rename:false,
    entries:f["controllers"].map{|c|[c["name"],c["actions"],c["callbacks"].size]},
    assumptions:"snapshot chain and lookup stable, standard action filters and unchanged action name; prior callbacks, all preceding predicates even on excluded filters, and around wrappers may halt or raise",
    scope:"before filter invocation only; missing route does not imply unreachable; conditional candidate is not a must-call"}))
end
