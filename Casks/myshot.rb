cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.4"
  sha256 arm:   "ed7038bb7209d3f5a163a67fdb985fec0fa7d054d3e77112bf4e23e35e138d08",
         intel: "98767fd6bfcb0276609016440b45d9d406b1cd5ac482f7ba27dece3638306403"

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
