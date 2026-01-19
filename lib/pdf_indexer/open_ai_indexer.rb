require "pdf-reader"
require "json"
require "openai"
require "fileutils"
require "dotenv/load"

module PdfIndexer
  class OpenAiIndexer
    INDEX_FILE = "./index.json"
    MODEL = "gpt-4o"

    def initialize(args)
      @client = OpenAI::Client.new(api_key: ENV["OPENAI_API_KEY"])
      @index = File.exist?(INDEX_FILE) ? JSON.parse(File.read(INDEX_FILE)) : {}
      @pdf_directory = args.first
    end

    def run
      Dir.glob("#{@pdf_directory}/*.pdf").each do |pdf_path|
        basename = File.basename(pdf_path, ".pdf")
        next if @index.key?(basename)

        text = extract_text(pdf_path)
        next unless text

        puts "Indexing #{basename}..."
        updated = update_index(text, basename)

        if updated
          @index = updated
          File.write(INDEX_FILE, JSON.pretty_generate(@index))
          puts "✅ Indexed #{basename}"
        else
          puts "⚠️ Failed to update index for #{basename}"
        end
      end
    end

    private

    # TODO - I should only do like the first page or something for testing.. this is doing all pages
    # I will eventually have to divide the text into "maximum" allowed character prompts to openAI
    def extract_text(path)
      reader = PDF::Reader.new(path)
      #reader.pages.map(&:text).join("\n")
      reader.pages[0..1].map(&:text).join("\n")
    rescue => e
      puts "Error reading #{path}: #{e.message}"
      nil
    end

    def prompt(manual_text, title)
      <<~PROMPT
        A new manual has been submitted for indexing. Update the following JSON index with a new entry. I will be supply the text for the manual, in multiple prompt requests, but they will always be this same prompt, just with the next round of text from the manual. The manual itself could contain an index, so feel free to leverage that as well. Might be kind of weird since indexes are typically at the end of text, so you would be leveraging it after you already updated my persisted index file that I send along with this prompt.. just something to keep in mind.

        === NEW MANUAL ===
        Title: #{title}
        Content:
        #{manual_text}

        === EXISTING INDEX ===
        #{@index.to_json}

        Return ONLY the updated JSON.
      PROMPT
    end

    def update_index(text, title)
      response = @client.chat(
        parameters: {
          model: MODEL,
          temperature: 0.2,
          messages: [
            { role: "system", content: "You are an indexing librarian AI." },
            { role: "user", content: prompt(text, title) }
          ]
        }
      )
      JSON.parse(response.dig("choices", 0, "message", "content"))
    rescue JSON::ParserError
      nil
    end
  end
end

