export class QuickPress {
  held = new Set();

  hold(event, run) {
    if (event.button > 0) return;
    event.preventDefault();
    this.held.add(event.currentTarget);
    run(event.currentTarget);
  }

  quiet(event) {
    event.preventDefault();
    this.held.delete(event.currentTarget);
  }

  tap(event, run) {
    if (this.held.delete(event.currentTarget)) return;
    run(event.currentTarget);
  }
}
