# Gem Ruby của repo (Bài 25): chỉ có fastlane, công cụ tự động hoá build, test và phát hành app iOS.
# Xem docs/bai-25-phat-hanh.md.
#
# Cài và chạy (macOS, Ruby 3.2 trở lên; Ruby đi kèm macOS là 2.6, quá cũ, dùng Homebrew hoặc rbenv):
#   bundle install                 # cài đúng phiên bản ghim ở dưới, sinh Gemfile.lock
#   bundle exec fastlane lanes     # liệt kê các lane trong fastlane/Fastfile
#   bundle exec fastlane test      # chạy unit test và UI test trên Simulator
#
# Luôn chạy qua `bundle exec`: dùng đúng phiên bản trong file này, không phải bản fastlane nào đó đã cài sẵn.
source "https://rubygems.org"

# Ghim đúng một phiên bản, như Firebase trong project.yml: hôm nay và tháng sau chạy cùng một fastlane.
# Nâng cấp thì sửa số ở đây qua Pull Request. Bản 2.242.0 cần Ruby >= 3.2 (bản 2.243.0 cần >= 3.3).
gem "fastlane", "2.242.0"
