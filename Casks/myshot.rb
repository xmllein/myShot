cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.8"
  sha256 arm:   "b66993cffea644c62dc8ed553c61436b185da61713473f20826b8f9d70b06b24",
         intel: "a467022af93105a3dd04b0f7bf0751df7fd3b7dca0ea996c9d1cb55642cc84a3"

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
