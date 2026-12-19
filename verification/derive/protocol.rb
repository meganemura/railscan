# frozen_string_literal: true

module Protocol
  # The token profile is for clients passing the library's own output.
  # No claim that String coercion excludes other callers.
  def protocol(row)
    owner,_,name = row[:key]
    if name == :subscribed && row[:body].match?(/\Astream_for\(\w+\)\z/) &&
        @sources.include?("class #{owner.delete_prefix("::")} < ApplicationCable::Channel") &&
        @sources.include?("class Channel < ActionCable::Channel::Base") &&
        File.read("#{@root}/Gemfile.lock").lines.map(&:strip).then { |l|
          l.include?("actioncable (8.1.4.1)") && l.include?("concurrent-ruby (1.3.8)") }
      add(row,-1,"streamExecutor",["ActionCable 8.1.4.1 default connection and server",
        "stream_for forwards stream_from","unsubscribed returns nil",
        "StreamEventLoop post uses ThreadPoolExecutor","concurrent-ruby 1.3.8 executor << returns self"],
        "",["nullable"])
    end
    if name == :== && row[:params].one? &&
        row[:body].match?(/\A(\w+)\.(is_a|instance_of)\?\((\w+|self\.class)\) && \1\.(\w+) == \4\z/)
      add(row,0,"kernelGuard",["input profile/standard Kernel guard receiver",
        "no BasicObject-only values","Ruby Kernel is_a? or instance_of? on ordinary objects"])
    end
    if name == :cast && row[:body] == "super&.upcase" &&
        @sources.include?("class #{owner.delete_prefix("::")} < ActiveModel::Type::String")
      attrs = @models.values.flat_map { _1["attributes"] }.select { "::#{_1["type"]}" == owner }
      if attrs.any? && attrs.all? { @schema.include?('t.string "' + _1["name"] + '"') }
        add(row,0,"input",["input profile/nullable DB text or same-domain writes",
          "ActiveModel::Type::String cast",*attrs.map { "registered string/#{_1["name"]}" }],"::String",["nullable"])
      end
    end
    return unless row[:params].one? &&
      @library.include?('def tracking_number(prefix = "SHP") = "#{prefix}-#{object_id}"') &&
      @library.include?('def self.url_for(number) = "https://track.example/#{number}"') &&
      @sources.include?("Tracking::Page.url_for(text)") && @sources.include?("def text = tracking_number(")
    arg = Regexp.escape(row[:params].first)
    evidence = case row[:body]
    when /\Atracking_link\(#{arg}\)\z/
      "tracking_link" if @library.include?('def tracking_link(number) = "Track #{number}: #{Tracking::Page.url_for(number)}"')
    when /\A\w+\.tracked\(#{arg}\)\z/
      "tracked" if @library.include?('def tracked(number) = find_by(id: number.to_s.split("-").last)')
    when /\AString\(#{arg}\)\.tracking_number\? && String\(#{arg}\)\.begins_with\?\(\w+\)\z/
      "tracking_number?" if @library.include?("def tracking_number? = match?(")
    when /\APage\.url_for\(#{arg}\)\z/
      "url_for" if owner.start_with?("::Tracking::")
    end
    if evidence
      add(row,0,"input",["vendor/#{@vendor}","input profile/tracking_number output only",
        "Tracking API/#{evidence}","interpolation produces String"],"::String",["forward"])
    end
  end
end
