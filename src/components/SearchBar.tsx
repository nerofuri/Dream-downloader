import { useState } from "react";

interface Props {
  initial?: string;
  onTrack: (value: string) => void;
  size?: "hero" | "compact";
}

export function SearchBar({ initial = "", onTrack, size = "hero" }: Props) {
  const [value, setValue] = useState(initial);

  function submit(e: React.FormEvent) {
    e.preventDefault();
    if (value.trim()) onTrack(value);
  }

  return (
    <form className={`search search--${size}`} onSubmit={submit} role="search">
      <span className="search__icon" aria-hidden="true">⌕</span>
      <input
        className="search__input"
        value={value}
        onChange={(e) => setValue(e.target.value)}
        placeholder="Enter your tracking number"
        aria-label="Tracking number"
        autoComplete="off"
        spellCheck={false}
      />
      <button className="search__btn" type="submit">
        Track
      </button>
    </form>
  );
}
