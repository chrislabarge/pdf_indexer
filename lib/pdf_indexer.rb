# frozen_string_literal: true
#
require_relative "pdf_indexer/version"
require_relative "pdf_indexer/open_ai_indexer"

require 'fileutils'
require 'open3'
require 'shellwords'

module PdfIndexer
  class Error < StandardError; end

  class Extracter
    def initialize(input_pdf, output_dir)
      @input_pdf = input_pdf
      @output_dir = output_dir
    end

    def run
      FileUtils.mkdir_p(@output_dir)

      %w[pdftotext pdfimages].each do |cmd|
        unless system("which #{cmd} > /dev/null 2>&1")
          abort("❌ Missing dependency: #{cmd}. Install via: sudo apt install poppler-utils")
        end
      end

      puts "📄 Extracting from: #{@input_pdf}"
      puts "📂 Output directory: #{@output_dir}"

      text_file = File.join(@output_dir, "content.txt")
      stdout, stderr, status = Open3.capture3("pdftotext -layout #{Shellwords.escape(@input_pdf)} #{Shellwords.escape(text_file)}")
      abort("❌ Text extraction failed: #{stderr}") unless status.success?

      puts "🖼️ Extracting images..."
      image_prefix = File.join(@output_dir, "page")
      stdout, stderr, status = Open3.capture3("pdfimages -all #{Shellwords.escape(@input_pdf)} #{Shellwords.escape(image_prefix)}")
      abort("❌ Image extraction failed: #{stderr}") unless status.success?

      manifest_file = File.join(@output_dir, "images_manifest.txt")
      File.open(manifest_file, "w") do |f|
        Dir.glob("#{@output_dir}/page-*").sort.group_by { |path| path.match(/page-(\d+)/)[1] }.each do |page, files|
          f.puts "PAGE #{page}: #{files.map { |fn| File.basename(fn) }.join(' ')}"
        end
      end

      puts "✅ Extraction complete!"
      puts "   - Text file: #{text_file}"
      puts "   - Images manifest: #{manifest_file}"
    end
  end
end
