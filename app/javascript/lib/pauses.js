export function pauseVerdict(answer, placed) {
  const total = answer.filter(Boolean).length;
  const found = answer.filter((pause, index) => pause && placed[index]).length;
  const extra = placed.filter((mark, index) => mark && !answer[index]).length;
  return { total, found, extra };
}
