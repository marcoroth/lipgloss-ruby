# frozen_string_literal: true

require "mkmf"

extension_name = "lipgloss"

def detect_platform
  cpu = RbConfig::CONFIG["host_cpu"]
  os = RbConfig::CONFIG["host_os"]

  arch = case cpu
         when /aarch64|arm64/ then "arm64"
         when /x86_64|amd64/ then "amd64"
         when /arm/ then "arm"
         when /i[3-6]86/ then "386"
         else cpu
         end

  goos = case os
         when /darwin/ then "darwin"
         when /mswin|mingw/ then "windows"
         else "linux"
         end

  "#{goos}_#{arch}"
end

platform = detect_platform
go_lib_dir = File.expand_path("../../go/build/#{platform}", __dir__)

puts "Looking for Go library in: #{go_lib_dir}"

unless File.exist?(File.join(go_lib_dir, "liblipgloss.a"))
  abort <<~ERROR
    Could not find liblipgloss.a for platform #{platform}

    Please build the Go archive first:
      cd go && go build -buildmode=c-archive -o build/#{platform}/liblipgloss.a .

    Or run:
      bundle exec rake go:build
  ERROR
end

go_lib_path = File.join(go_lib_dir, "liblipgloss.a")

# Development and preview Rubies (RUBY_PATCHLEVEL == -1) define RUBY_ABI_VERSION and look
# up `ruby_abi_version` in every extension they load, so on darwin it has to be exported
# next to Init_lipgloss. Release Rubies do not define the symbol, and exporting it there
# would fail to link. Checked before $LDFLAGS is extended, since mkmf links its test
# programs with $LDFLAGS and they do not define Init_lipgloss.
ruby_abi_check = have_macro("RUBY_ABI_VERSION", "ruby.h")

$LDFLAGS << " -L#{go_lib_dir}"
$INCFLAGS << " -I#{go_lib_dir}"

case RbConfig::CONFIG["host_os"]
when /darwin/
  $LDFLAGS << " -Wl,-load_hidden,#{go_lib_path}"
  $LDFLAGS << " -Wl,-exported_symbol,_Init_lipgloss"
  $LDFLAGS << " -Wl,-exported_symbol,_ruby_abi_version" if ruby_abi_check
  $LDFLAGS << " -framework CoreFoundation -framework Security -framework SystemConfiguration"
  $LDFLAGS << " -lresolv"
when /linux/
  $LOCAL_LIBS << " #{go_lib_path}"
  $LDFLAGS << " -Wl,--exclude-libs,ALL"
  $LDFLAGS << " -lpthread -lm -ldl"
  $LDFLAGS << " -lresolv" if find_library("resolv", "res_query")
end

$srcs = [
  "color.c",
  "extension.c",
  "list.c",
  "style_border.c",
  "style_spacing.c",
  "style_unset.c",
  "style.c",
  "table.c",
  "tree.c"
]

create_makefile("#{extension_name}/#{extension_name}")
