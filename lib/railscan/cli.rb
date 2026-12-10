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
             railscan check [--json] [--frozen] [PATH ...]
             railscan untyped [--json]
    TEXT

    # @rbs @out: IO
    # @rbs @err: IO
    # @rbs @workspace: Workspace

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
      options = { json: false, frozen: false } #: Hash[Symbol, bool]
      parser = OptionParser.new
      parser.on("--json") { options[:json] = true }
      parser.on("--frozen") { options[:frozen] = true } if command == "check"
      paths = parser.parse(args)
      return usage unless paths.empty? || command == "check"

      case command
      when "facts" then facts(json: options.fetch(:json))
      when "rbs" then rbs
      when "check" then check(paths, json: options.fetch(:json), frozen: options.fetch(:frozen))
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
      Declarations.read(@workspace.root, project.libraries(File.join(Workspace::SIGNATURES, "x.rbs")))
    end

    # @rbs paths: Array[String]
    # @rbs json: bool
    # @rbs frozen: bool
    #: (Array[String], json: bool, frozen: bool) -> Integer
    def check(paths, json:, frozen:)
      project = Project.new(@workspace.root)
      declared = declarations(project)
      facts = frozen ? frozen_facts : @workspace.fresh_facts
      return 2 unless facts

      if frozen
        if (stale = @workspace.stale_signature(facts, declared))
          @err.puts "railscan: #{stale} does not match #{Workspace::FACTS}; run railscan rbs"
          return 2
        end
      else
        @workspace.write_signatures(facts, declared)
      end

      unless project.reads?(File.join(Workspace::SIGNATURES, "x.rbs"))
        @err.puts "railscan: the Steepfile reads no signature in #{Workspace::SIGNATURES}; add signature \"#{Workspace::SIGNATURES}\" to a target"
      end
      found = project.diagnostics(paths).map do |diagnostic, call|
        call ? Diagnosis.rewrite(diagnostic, call, facts) : diagnostic
      end
      found.each { @out.puts(json ? JSON.generate(_1.to_h) : _1.to_s) }
      @err.puts "#{found.size} diagnostic#{found.size == 1 ? "" : "s"}" unless json
      found.empty? ? 0 : 1
    end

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
