# DecisionRail in three minutes

If the editor asks whether you trust the authors of the files, accept. The terminal needs it.
The terminal prints the console link, the username and the command that shows the password.
If it does not, run `bash .devcontainer/start.sh`.

1. **Sign in** as `demo-merchant`.
2. **Authorize a payment**, then open it. The page shows the stored decision, with its risk score.
3. **Capture it**, then refund part of it. The accounts always balance.
4. **Stop Kafka.** Run this in the terminal:

   ```bash
   ./scripts/async-demo.sh
   ```

   It stops the Kafka container, makes a payment during the outage, starts Kafka again and checks that
   the waiting event is delivered. It makes 27 checks in total.

All money is synthetic. The passwords were generated for this codespace only.

**When you finish,** delete the codespace at [github.com/codespaces](https://github.com/codespaces). A stopped
codespace still uses your storage allowance.
