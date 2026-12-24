cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.1.1"
  sha256 arm:   "7f741ce560a68ff2b553c3c21d182bdd70250168091f2f08242859e6934c91a1",
         intel: "5efb35c829ac1065507aef2dc25ee20f5bbee1f9e47be8947e8138f29d5a9c33"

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
