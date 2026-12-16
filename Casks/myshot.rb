cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.3"
  sha256 arm:   "375cfa2569d1f6f65c8216f37f644aa871475005bd69004f5ad1d97e4522bddc",
         intel: "b6bd4e902c63f6ab1a63bae422addcc42ddf0b75466a99be1649528a9303b83e"

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end
