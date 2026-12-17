cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.5"
  sha256 arm:   "554088f6317bcdb0db7a16889bc7d0e7322f10acd661e98b7bddf876d306564f",
         intel: "7094ce23950e6cefc467b1ccee73ae5ee9ef434e4600b41edd06755f32c63fb0"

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
