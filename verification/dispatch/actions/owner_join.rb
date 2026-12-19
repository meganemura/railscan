require "json"
require "prism"
require "digest"
module OwnerJoin
  module_function
  def reason(row,owners,anchor)
    owner,single,name=row.fetch("key")
    owner=owner.delete_prefix("::")
    key=single ? "self.#{name}" : name
    raw=owners.dig(owner,"methods",key)
    return "missing method" unless raw
    check=anchor.dig("checks",owner)
    return "unresolved or stale constant" unless check && check["unique"] && check["count"]==1
    bound=check.dig("methods",key)
    return "displaced" unless bound && bound["direct"]
    return "alias" unless [raw["original"],bound["original"]].all? { _1==name }
    return "visibility" unless [raw["visibility"],bound["visibility"]].all? { _1==row["visibility"] }
    return "owner" unless single ? raw["owner"].nil? : raw["owner"]==owner
    return "source" unless [raw,bound].all? { |r|
      r["file"] && (r["file"]==row["path"] || r["file"].end_with?("/"+row["path"])) &&
        r["sha"]==row["sha"] && r["line"]==row["line"]
    }
    "snapshot match"
  end

  def run(root,input,out,owners_file=nil,anchor_file=nil)
    ledger=JSON.parse(File.read(input))
    owners=owners_file && JSON.parse(File.read(owners_file))
    anchor=anchor_file && JSON.parse(File.read(anchor_file))
    if anchor
      raise "owner digest" unless anchor["owners"]==Digest::SHA256.file(owners_file).hexdigest
      raise "different boot" unless anchor["boot"]==ledger["boot"]
    end
    rows=ledger.fetch("rows").select { _1["type"] }.map do |arg|
      raise unless arg["definition"].one?
      path,byte=arg["definition"].first
      sha=ledger.fetch("sources").fetch(path)
      raise path unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
      tree=Prism.parse_file("#{root}/#{path}")
      raise unless tree.success?
      node=tree.value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==byte && n.name.to_s==arg["key"].last }
      raise unless node
      row=arg.slice("key","param","type","visibility").merge("path"=>path,"byte"=>byte,"line"=>node.location.start_line,"sha"=>sha)
      why=if !path.start_with?("app/models/")
        "outside model snapshot"
      elsif !anchor
        "missing same-boot anchor"
      else
        reason(row,owners,anchor)
      end
      row.merge("status"=>why,"complete"=>false)
    end
    File.write(out,JSON.pretty_generate({verified:false,boot:ledger["boot"],rows:,
      assumptions:["same-process capture and unchanged lookup epoch are required; digest equality alone is insufficient","matching a callee does not close incoming edges"]}))
    p rows.map { _1["status"] }.tally
  end
end
OwnerJoin.run(*ARGV) if $PROGRAM_NAME==__FILE__
