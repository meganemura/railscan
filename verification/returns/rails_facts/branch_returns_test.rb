# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "branch_returns"

Dir.mktmpdir do |root|
  source = <<~SRC
    class Ship
      def ready?
        name.present? && status != 1
      end
    end
    class Box
      def stored?
        code?
      end
      def usable?
        stored? && size > 0
      end
      def guarded?
        return false unless code
        return true if fast
        size > 0
      end
      def unknown_exit?
        return 0 if fast
        false
      end
      def accepts?(item)
        item && item.size > 0
      end
      def optional?(item = nil)
        !item
      end
      def arbitrary?
        code || size > 0
      end
      def recursive?
        recursive?
      end
      def valid?
        case item
        when Ship then item.ready?
        else false
        end
      end
      def missing?
        case item
        when Ship then item.ready?
        end
      end
      def unsafe?
        name&.present?
      end
      def escape?
        (return nil if flag).nil?
      end
    end
  SRC
  FileUtils.mkdir_p("#{root}/app/models")
  File.write("#{root}/app/models/box.rb",source)
  boot = {}
  owner = nil
  source.lines.each_with_index do |line,i|
    if line =~ /^class (\w+)/
      owner = $1
      boot[owner] = {"methods"=>{}}
    elsif line =~ /def (\w+\?)/
      boot[owner]["methods"][$1] = {"owner"=>owner,"sha"=>Digest::SHA256.hexdigest(source),"line"=>i+1,"original"=>$1}
    end
  end
  role = {"owner"=>"Box","name"=>"item","kind"=>"association","type"=>"::ActiveRecord::Base?",
          "deps"=>[{"reflection"=>{"macro"=>"belongs_to"}}]}
  results = ->(rows) { RailsFacts::BranchReturns.new(root,boot,{"mode"=>"boot","rows"=>rows}).run.to_h { [_1[:key].last,_1[:type]] } }
  run = ->(rows) { results.call(rows).keys }
  raise unless run.call([role]) == %w[accepts? guarded? usable? valid? ready?]
  raise unless run.call([]) == %w[accepts? guarded? usable? ready?]
  boot["Box"]["methods"]["code?"] = {"original"=>"code?","attribute"=>true}
  column = {"owner"=>"Box","kind"=>"column","name"=>"code","type"=>"::Integer?"}
  raise unless results.call([column])["usable?"] == "bool"
  raise unless run.call([column]) == %w[accepts? guarded? stored? usable? ready?]
  boot["Box"]["methods"]["code?"]["attribute"] = false
  raise unless run.call([column]) == %w[accepts? guarded? usable? ready?]
  boot["Ship"]["methods"]["ready?"]["sha"] = "stale"
  raise unless results.call([role]) == {"accepts?"=>"bool?","guarded?"=>"bool","usable?"=>"bool?"}
end
