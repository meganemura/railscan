# frozen_string_literal: true
require "open3"
module Registrations
  def registrations(path)
    return {} unless path
    rows = File.readlines(path).map { JSON.parse(_1) }
    raise "empty evidence" if rows.empty?
    # The String projection is derived locally by Protocol, never as an integer.
    strings,rows = rows.partition { _1["rule"] == "rails.string.cast.upcase" }
    unless strings.empty?
      warn "Not using #{strings.size} String registration(s) as integer evidence"
      File.write("#{@out}/unused-string-inputs.json",JSON.pretty_generate(strings))
    end
    projections = strings.map { |e| {rule:e.fetch("rule"),owner:"",site:e["path"].to_s,payload:JSON.generate(e)} }
    seen = []
    profile = {}
    rows.each do |e|
      file,sha,pos,arg = e.fetch_values("path","sha","name_byte","parameter_byte")
      matches = @rows.select do |r|
        n = r[:node]
        r[:path] == file && r[:sha] == sha && n.name_loc.start_offset == pos &&
          n.parameters.compact_child_nodes.one? && n.parameters.compact_child_nodes.first.location.start_offset == arg
      end
      raise "site mismatch" unless matches.one?
      row = matches.first
      method = {"registered.attribute.constructor" => :initialize,"sqlite.integer.read" => :deserialize}.fetch(e.fetch("rule"))
      raise "method mismatch" unless row[:key].last == method && row[:params] == [e.fetch("name")]
      raise "duplicate registration" if seen.include?(row[:key])
      seen << row[:key]
      adapter = row[:key].first.delete_prefix("::")
      slots = @models.values.flat_map do |model|
        model["attributes"].filter_map { [model["name"],_1["name"]] if _1["type"] == adapter }
      end
      sources = e.fetch("sources")
      raise "incomplete model set" unless slots.any? && slots.sort == sources.map { _1.fetch_values("model","column") }.sort
      sources.each do |s|
        raise "wrong evidence" unless s["sql"] == "INTEGER" && s["adapter"] == adapter && s["sha"] == sha &&
          s["cast_sha"] == sha && s["verified"] == false && s["reads"].match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      end
      classes = sources.map { "::#{_1["reads"]}" }.uniq.sort
      inferred = case e.fetch("rule")
                 when "sqlite.integer.read" then "::Integer?"
                 when "registered.attribute.constructor" then "(" + classes.map { "singleton(#{_1})" }.join(" | ") + ")"
                 end
      raise "different contract" unless e["type"] == inferred && e["verified"] == false
      projections << {rule:e.fetch("rule"),owner:adapter,site:"#{file}@#{pos}@#{arg}",payload:JSON.generate(e)}
      profile[adapter] ||= [classes,[]]
      raise "inconsistent registration" unless profile[adapter][0] == classes
      profile[adapter][1] |= e.fetch("requires")
    end
    input = "#{@out}/registration-partition.json"
    File.write(input,JSON.generate(projections))
    result,status = Open3.capture2e("lean","--run",File.join(__dir__,"Partition.lean"),input)
    raise result unless status.success?
    grouped = JSON.parse(result.lines.last).to_h
    raise "owner drift" unless grouped.keys.reject(&:empty?).sort == profile.keys.sort
    raise "string leaked" unless grouped.fetch("",[]).empty?
    profile.each do |adapter,(_,deps)|
      payloads = grouped.fetch(adapter).sort
      raise "incomplete partition" unless payloads == projections.select { _1[:owner] == adapter }.map { _1[:payload] }.sort
      deps.sort!
      deps << "registrations/#{adapter}/#{Digest::SHA256.hexdigest(JSON.generate(payloads))}"
    end
    profile
  end
end
