You need an Academic Cloud API Key via: 
https://saia.gwdg.de/keys 
and put it under REDACTED in models.json:

```
    "academiccloud": {
      "baseUrl": "https://chat-ai.academiccloud.de/v1",
      "api": "openai-completions",
      "apiKey": "REDACTED",
      "compat": {
        "supportsDeveloperRole": false
      },
```

Put the four files into your working dir, change in your working dir and run 
```
make shell
```
