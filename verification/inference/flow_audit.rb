# frozen_string_literal: true
require "sigfactory"
require "tmpdir"
require "fileutils"
require "json"
require "digest"

root,output,*dirs = ARGV
facts = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json")
noted = Sigfactory::CLI.new(root: root).send(:prepare, frozen: true).first if ENV["NOTED"]
raise "missing baseline" if ENV["NOTED"] && !noted
reports = dirs.map do |dir|
  Dir.mktmpdir do |copy|
    %w[Steepfile app test].each { FileUtils.cp_r("#{root}/#{_1}",copy) }
    metadata = File.join(dir,"..","contexts.json")
    notes = File.file?(metadata) ? JSON.parse(File.read(metadata)).fetch("notes") : []
    raise unless notes.empty? || noted
    noted&.checked_files&.each do |path|
      raise unless path.start_with?("app/","test/") && !path.split("/").include?("..")
      lines = noted.source(path).lines
      notes.select { _1["path"] == path }.each do |n|
        raise unless Digest::SHA256.file(File.join(root,path)).hexdigest == n["sha"]
        line = n["line"] - 1
        raise if lines.fetch(line).include?("# @")
        lines[line] = "#{lines[line].chomp} # @implements #{n.fetch('owner')}\n"
      end
      File.write(File.join(copy,path),lines.join)
    end
    Dir.mkdir("#{copy}/sig")
    FileUtils.cp_r(dir,"#{copy}/sig/sigfactory")
    project = Sigfactory::Project.open(copy)
    project.reading(facts.libraries.loaded)
    entries = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
    files = project.call_files(project.checked_files)
    raise project.failed.inspect unless project.failed.empty? && files.all? { _1["status"] == "typed" }
    calls = files.flat_map do |file|
      file.fetch("calls").map do |c|
        [[file["path"],*c.values_at("start","end","method_name")],c["kind"],c["method_decls"]]
      end
    end
    expressions = files.flat_map do |file|
      file.fetch("calls").map do |call|
        text = call["return_type"].to_s
        grade = if text.empty? || call["kind"] != "typed" then "unresolved"
                elsif text.match?(/\b(?:untyped|top|bot|void)\b|\(\?\)/) then "open"
                else "specified"
                end
        [grade,text,call["receiver_type"],call["arguments"]]
      end
    end
    p [project.class,dir,entries.size,calls.map { _1[1] }.tally,expressions.map(&:first).tally]
    sources = files.to_h { |f| [f["path"],Digest::SHA256.file(File.join(root,f["path"])).hexdigest] }
    {reader: project.class.to_s, dir:, entries:, calls:, expressions:,sources:}
  end
end
reports.each do |r|
  raise "population drift" unless reports.first[:calls].map(&:first).tally == r[:calls].map(&:first).tally
  a,b = [reports.first,r].map { |x| x[:calls].select { _1[1] == "typed" }.map(&:first).tally }
  r[:lost] = a.keys.select { a[_1] > b.fetch(_1,0) }
  r[:added] = b.keys.select { b[_1] > a.fetch(_1,0) }
  r[:new_notes] = r[:entries].tally.select { |k,n| n > reports.first[:entries].count(k) }
  p [r[:lost].size,r[:added].size,r[:new_notes].size]
end
File.write(output,JSON.pretty_generate(reports))
