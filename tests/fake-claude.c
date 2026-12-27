/* Stands in for Claude Code: writes each line it's given to $HOME/heard. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
  char line[8192], path[1024];
  snprintf(path, sizeof path, "%s/heard", getenv("HOME"));
  while (fgets(line, sizeof line, stdin)) {
    FILE *f = fopen(path, "a");
    fputs(line, f);
    fclose(f);
  }
  return 0;
}
