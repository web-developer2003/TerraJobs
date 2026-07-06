import 'package:flutter/material.dart';

import '../../models/job.dart';

class ActionsSection extends StatelessWidget {
  const ActionsSection({
    super.key,
    required this.job,
    required this.isWorker,
    required this.isHirer,
    required this.busy,
    required this.onApply,
    required this.onStart,
    required this.onCancel,
    required this.onAppliedChat,
  });

  final Job job;
  final bool isWorker;
  final bool isHirer;
  final bool busy;
  final VoidCallback onApply;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final VoidCallback? onAppliedChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Worker: apply
        if (isWorker && job.isPosted)
          FilledButton.icon(
            onPressed: busy ? null : onApply,
            icon: const Icon(Icons.send),
            label: const Text('Apply for this job'),
          ),

        // Worker: chat when applied but not yet offered
        if (isWorker &&
            job.myApplicationStatus == 'applied' &&
            job.isPosted &&
            onAppliedChat != null) ...[
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Chat with the hirer'),
              subtitle: const Text('Discuss details while you wait.'),
              onTap: onAppliedChat,
            ),
          ),
        ],

        // Hirer: start when attached
        if (isHirer && job.status == 'attached') ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy ? null : onStart,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Mark job as started'),
          ),
        ],

        // Cancel — any role while job is still active
        if (['posted', 'attached', 'in_progress', 'proof_uploaded']
            .contains(job.status)) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: busy ? null : onCancel,
            icon: const Icon(Icons.close),
            label: const Text('Cancel job'),
          ),
        ],
      ],
    );
  }
}
