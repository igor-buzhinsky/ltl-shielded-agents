# Format of a reviewer's findings file

Write one Markdown file, `findings.md`, in the folder you were given. Start with:

```
Model: <your exact model id>
Reviewed: <what you were given, with the commit if you know it>
Not checked: <what you did not or could not check>
```

Then one block per finding, most important first:

```
### <number>. <the finding in one sentence>
Place: <section, paragraph, table or line; quote the words you mean>
Problem: <what is wrong, unclear or missing, and for whom>
Evidence: <where you checked it: file and place, table cell, page of a cited paper;
          "reader's impression" for presentation findings>
Change: <the smallest change that would fix it; an example wording only as an illustration>
Importance: high | medium | low, with one reason
Changes meaning or a number: yes | no | unsure
```

Rules:

* Report, do not edit. Change no file other than your findings file.
* Every finding names its evidence. A finding without evidence is a question: mark it so.
* Do not soften a finding, and do not invent one. "Nothing found in Section 6" is a result.
* If your prompt names a file `also-cover.md`, open it only after your own list is written,
  and add what it brings under the heading `## Also cover`.
