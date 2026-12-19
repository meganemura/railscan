require "json"
require "prism"
require "digest"
root,out,*paths=ARGV
raise unless paths.size==8
rows=paths.each_slice(4).map do |files|
  files.each_slice(2).with_index.map do |(report,delta),index|
    d=JSON.parse(File.read(delta))
    raise unless d.except("gains").values.all?(&:empty?)
    doc=JSON.parse(File.read(report)).fetch("files")
    d["gains"].map do |path,start,finish,name|
      src=File.read(File.join(root,path))
      tree=Prism.parse(src)
      raise unless tree.success?
      call=tree.value.breadth_first_search do |n|
        Prism::CallNode===n && n.name.to_s==name &&
          [n.location.start_line,n.location.start_column]==start.values_at("line","column")
      end
      raise unless Prism::BlockNode===call.block
      last=index==0 ? (call.closing_loc || call.arguments&.location || call.message_loc) : call.location
      raise [name,finish].inspect unless [last.end_line,last.end_column]==finish.values_at("line","column")
      file=doc.find{|f|f["path"]==path}
      matches=file.fetch("calls").select{|c|c.values_at("start","end","method_name")==[start,finish,name]}
      raise unless matches.one? && matches.first["kind"]=="typed"
      decls,type=matches.first.values_at("method_decls","return_type")
      raise unless decls.one?
      load_hook=%w[on_load after_initialize].include?(name)
      phases=load_hook ? ["prior loads before append","future load after append"] : ["later test lifecycle"]
      dispatch=case name
      when "on_load"
        args=call.arguments.arguments
        raise unless args.one? && Prism::SymbolNode===args.first
        [args.first.unescaped,"class_eval or instance_eval on each base"]
      when "after_initialize"
        ["after_initialize","lexical self and explicit base"]
      when "setup","teardown"
        [name,"instance callback"]
      else raise name
      end
      raise unless type==(load_hook ? "::Array[[(::Proc | nil), ::Hash[::Symbol, bool]]]" : "::Array[::Class]")
      [path,Digest::SHA256.hexdigest(src),start,name,decls,type,phases,dispatch]
    end.sort_by(&:to_s)
  end
end
raise unless rows.all?{|a,b|a==b}
all,partial=rows.map(&:first)
raise unless all.map{|r|r[3]}.tally=={"on_load"=>6,"after_initialize"=>2,"setup"=>2,"teardown"=>2}
raise unless all.select{|r|%w[setup teardown].include?(r[3])}==partial
File.write(out,JSON.pretty_generate({all:,partial:,verified:false,rename:false}))
