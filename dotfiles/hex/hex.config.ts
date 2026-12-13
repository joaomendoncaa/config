import { defineHexConfig } from "@hex/commands"

// The spoken-punctuation set from the previous dictation setup, for the marks
// Hex's built-in Spoken symbols does not cover. Hex's own pass runs first;
// anything it already converted simply no longer matches here.
const spoken: [string, string][] = [
  ["question mark", "?"],
  ["exclamation mark", "!"],
  ["exclamation point", "!"],
  ["open parenthesis", "("],
  ["close parenthesis", ")"],
  ["open paren", "("],
  ["close paren", ")"],
  ["open bracket", "["],
  ["close bracket", "]"],
  ["open brace", "{"],
  ["close brace", "}"],
  ["at symbol", "@"],
  ["at sign", "@"],
  ["dollar sign", "$"],
  ["percent sign", "%"],
  ["plus sign", "+"],
  ["equals sign", "="],
  ["forward slash", "/"],
  ["single quote", "'"],
  ["double quote", '"'],
  ["full stop", "."],
  ["period", "."],
  ["comma", ","],
  ["colon", ":"],
  ["semicolon", ";"],
  ["dash", "-"],
  ["hyphen", "-"],
  ["underscore", "_"],
  ["hashtag", "#"],
  ["hash", "#"],
  ["percent", "%"],
  ["ampersand", "&"],
  ["asterisk", "*"],
  ["plus", "+"],
  ["equals", "="],
  ["backslash", "\\"],
  ["slash", "/"],
  ["pipe", "|"],
  ["tilde", "~"],
  ["backtick", "`"],
  ["tab", "\t"],
]

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
}

function spokenPunctuation(text: string): string {
  for (const [phrase, symbol] of spoken) {
    text = text.replace(new RegExp(`\\b${escapeRegExp(phrase)}\\b`, "gi"), symbol)
  }
  // Close up the marks that take no space before them, and open marks that
  // take none after, as the previous setup's spacing pass did.
  text = text.replace(/\s+([.,?!;:%)\]}>])/g, "$1")
  text = text.replace(/([(\[{<])\s+/g, "$1")
  text = text.replace(/([@$#])\s+/g, "$1")
  return text
}

export default defineHexConfig({
  transformations: {
    "spoken-punctuation": {
      name: "Spoken punctuation",
      description: "Turn period, question mark, and the other spoken marks into characters",
      timeout: 1000,
      transform: (text) => spokenPunctuation(text),
    },
  },
})
