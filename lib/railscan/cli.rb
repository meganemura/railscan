# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "optparse"
require_relative "workspace"
require_relative "project"

module Railscan
  # The railscan command, run from the app root. It prints to the given IOs
  # and returns the exit status.
  class CLI
    USAGE = <<~TEXT #: String
      usage: railscan facts [--json]
             railscan rbs
             railscan check [--json] [--frozen] [--no-baseline] [PATH ...]
             railscan baseline
             railscan unchecked [--json] [PATH ...]
             railscan untyped [--json]
    TEXT

    # @rbs @out: IO
    # @rbs @err: IO
    # @rbs @workspace: Workspace

    # A signature file railscan writes: what reads? and libraries ask about.
    SIGNATURE = File.join(Workspace::SIGNATURES, "x.rbs") #: String

    # @rbs stdout: IO
    # @rbs stderr: IO
    # @rbs root: String
    def initialize(stdout: $stdout, stderr: $stderr, root: Dir.pwd) #: void
      @out = stdout
      @err = stderr
      @workspace = Workspace.new(root)
    end

    # @rbs argv: Array[String]
    #: (Array[String]) -> Integer
    def run(argv)
      command, *args = argv
      options = { json: false, frozen: false, baseline: true } #: Hash[Symbol, bool]
      parser = OptionParser.new
      parser.on("--json") { options[:json] = true } unless command == "baseline"
      if command == "check"
        parser.on("--frozen") { options[:frozen] = true }
        parser.on("--no-baseline") { options[:baseline] = false }
      end
      paths = parser.parse(args)
      return usage unless paths.empty? || %w[check unchecked].include?(command)

      case command
      when "facts" then facts(json: options.fetch(:json))
      when "rbs" then rbs
      when "check" then check(paths, json: options.fetch(:json), frozen: options.fetch(:frozen), baseline: options.fetch(:baseline))
      when "baseline" then baseline
      when "unchecked" then unchecked(paths, json: options.fetch(:json))
      when "untyped" then untyped(json: options.fetch(:json))
      else usage
      end
    rescue OptionParser::ParseError => e
      @err.puts "railscan: #{e.message}"
      usage
    rescue Workspace::BootFailed => e
      @err.puts e.output unless e.output.empty?
      @err.puts "railscan: #{e.message}"
      1
    rescue Facts::Invalid => e
      @err.puts "railscan: the facts the app gave cannot be read: #{e.message}"
      1
    rescue Declarations::Invalid => e
      @err.puts "railscan: #{e.message}"
      1
    rescue Baseline::Invalid => e
      @err.puts "railscan: #{Workspace::BASELINE} cannot be read (#{e.message}); run railscan baseline"
      2
    rescue Project::NoSteepfile => e
      @err.puts "railscan: #{e.message}"
      2
    end

    private

    #: () -> Integer
    def usage
      @err.print USAGE
      2
    end

    # @rbs json: bool
    #: (json: bool) -> Integer
    def facts(json:)
      facts = @workspace.reflect
      @out.print facts.to_json if json
      @err.puts "railscan: wrote #{Workspace::FACTS} (#{facts.models.size} models)" unless json
      0
    end

    #: () -> Integer
    def rbs
      declared = declarations(Project.new(@workspace.root))
      @workspace.write_signatures(@workspace.fresh_facts, declared).each do |path|
        @out.puts "#{File.file?(File.join(@workspace.root, path)) ? "wrote" : "removed"} #{path}"
      end
      0
    end

    # What the signatures outside sig/railscan/ declare, read before
    # anything is written, so a file that does not parse stops railscan.
    # @rbs project: Project
    #: (Project) -> Declarations
    def declarations(project)
      Declarations.read(@workspace.root, project.libraries(SIGNATURE))
    end

    # Type checks the app and prints what the shelf does not hold. With
    # paths, the shelf is judged for those files only: the run cannot know
    # whether an entry of another file still occurs.
    # @rbs paths: Array[String]
    # @rbs json: bool
    # @rbs frozen: bool
    # @rbs baseline: bool
    #: (Array[String], json: bool, frozen: bool, baseline: bool) -> Integer
    def check(paths, json:, frozen:, baseline:)
      # Read first, so a shelf that cannot be read stops railscan before
      # the type check.
      shelf = (@workspace.baseline if baseline)
      prepared = prepare(frozen: frozen) or return 2
      project, facts = prepared
      unless project.reads?(SIGNATURE)
        @err.puts "railscan: the Steepfile reads no signature in #{Workspace::SIGNATURES}; add signature \"#{Workspace::SIGNATURES}\" to a target"
      end
      wanted = paths.map { @workspace.relative(_1) }
      found = diagnose(project, facts, wanted)
      result = shelf&.apply(found, paths: wanted.empty? ? nil : wanted) || Baseline::Result.new(printed: found, hidden: 0, stale: 0)
      result.printed.each { @out.puts(json ? JSON.generate(_1.to_h) : _1.to_s) }
      if result.stale.positive?
        @err.puts "railscan: #{Workspace::BASELINE} holds #{count(result.stale, "diagnostic")} that no longer #{result.stale == 1 ? "occurs" : "occur"}; run railscan baseline"
      end
      @err.puts summary(result, shelf: !shelf.nil?) unless json
      return 2 if frozen && result.stale.positive?

      result.printed.empty? ? 0 : 1
    end

    # Puts every diagnostic railscan did not rewrite on the shelf, and prints
    # what the shelf leaves out, as the next check will. A shelf written
    # while the Steepfile reads none of railscan's signatures would hold
    # what those signatures explain, so railscan refuses to write it.
    #: () -> Integer
    def baseline
      prepared = prepare(frozen: false) or return 2
      project, facts = prepared
      unless project.reads?(SIGNATURE)
        @err.puts "railscan: the Steepfile reads no signature in #{Workspace::SIGNATURES}, so the baseline would hold what railscan explains; add signature \"#{Workspace::SIGNATURES}\" to a target"
        return 2
      end
      found = diagnose(project, facts, [])
      shelf = Baseline.of(found)
      wrote = @workspace.write_baseline(shelf)
      result = shelf.apply(found)
      result.printed.each { @out.puts _1.to_s }
      @err.puts "railscan: #{wrote ? "wrote #{Workspace::BASELINE}" : "#{Workspace::BASELINE} is up to date"}"
      @err.puts summary(result, shelf: true)
      0
    end

    # The query calls railscan could not check and why, and how many of all
    # of them it checks.
    # @rbs paths: Array[String]
    # @rbs json: bool
    #: (Array[String], json: bool) -> Integer
    def unchecked(paths, json:)
      prepared = prepare(frozen: false) or return 2
      project, facts = prepared
      report = Unchecked.of(project.queries(paths.map { @workspace.relative(_1) }), facts)
      report.entries.each { @out.puts(json ? JSON.generate(_1.to_h) : _1.to_s) }
      @err.puts report.summary
      0
    end

    # The project, and the facts its signatures were written from: the
    # committed ones when frozen, which must match what they were written
    # from, and otherwise the app's facts, with the signatures brought up
    # to date. nil when frozen and the committed files are stale.
    # @rbs frozen: bool
    #: (frozen: bool) -> [Project, Facts]?
    def prepare(frozen:)
      project = Project.new(@workspace.root)
      declared = declarations(project)
      facts = frozen ? frozen_facts : @workspace.fresh_facts
      return nil unless facts

      if frozen
        if (stale = @workspace.stale_signature(facts, declared))
          @err.puts "railscan: #{stale} does not match #{Workspace::FACTS}; run railscan rbs"
          return nil
        end
      else
        @workspace.write_signatures(facts, declared)
      end
      [project, facts]
    end

    # Every diagnostic of the files, each rewritten in the model's words
    # when the facts explain it.
    # @rbs project: Project
    # @rbs facts: Facts
    # @rbs paths: Array[String]
    #: (Project, Facts, Array[String]) -> Array[Diagnostic]
    def diagnose(project, facts, paths)
      project.diagnostics(paths).map do |diagnostic, call|
        call ? Diagnosis.rewrite(diagnostic, call, facts) : diagnostic
      end
    end

    # @rbs result: Baseline::Result
    # @rbs shelf: bool
    #: (Baseline::Result, shelf: bool) -> String
    def summary(result, shelf:)
      printed = count(result.printed.size, "diagnostic")
      shelf ? "#{printed} (#{result.hidden} in the baseline)" : printed
    end

    # @rbs number: Integer
    # @rbs noun: String
    #: (Integer, String) -> String
    def count(number, noun) = "#{number} #{noun}#{number == 1 ? "" : "s"}"

    # The facts as committed, for CI: a missing or stale file is a failure,
    # never a reason to boot the app.
    #: () -> Facts?
    def frozen_facts
      path = File.join(@workspace.root, Workspace::FACTS)
      unless File.file?(path)
        @err.puts "railscan: #{Workspace::FACTS} is missing; run railscan rbs"
        return nil
      end
      begin
        facts = Facts.load(path)
      rescue Facts::Invalid => e
        @err.puts "railscan: #{Workspace::FACTS} cannot be read (#{e.message}); run railscan rbs"
        return nil
      end
      if (changed = @workspace.changed_input(facts))
        @err.puts "railscan: #{changed} changed since #{Workspace::FACTS} was written; run railscan rbs"
        return nil
      end
      facts
    end

    # What the facts leave untyped and what the signatures leave out, by
    # the class or module each belongs to.
    # @rbs json: bool
    #: (json: bool) -> Integer
    def untyped(json:)
      declared = declarations(Project.new(@workspace.root))
      facts = @workspace.fresh_facts
      owned = facts.models.flat_map { |model| model.untyped.map { [model.name, _1] } } #: Array[[String, Facts::Untyped]]
      entries = owned + Signatures.untyped(facts, declared)
      entries.each_with_index.sort_by { |(owner, _), index| [owner, index] }.each do |(owner, entry), _|
        if json
          @out.puts JSON.generate({ owner: owner, subject: entry.subject, reason: entry.reason, fix: entry.fix })
        else
          @out.puts "#{owner} #{entry.subject}: #{entry.reason}"
          @out.puts "  fix: #{entry.fix}" if entry.fix
        end
      end
      0
    end
  end
end
