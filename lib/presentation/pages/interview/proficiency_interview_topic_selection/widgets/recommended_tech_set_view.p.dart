part of '../proficiency_interview_topic_selection_page.dart';

class _RecommendedTechSetsView extends ConsumerWidget
    with
        ProficiencyInterviewTopicSelectionState,
        ProficiencyInterviewTopicSelectionEvent {
  const _RecommendedTechSetsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobGroups = userJobGroupCollection(ref);
    final skills = userSkillCollection(ref);

    if (jobGroups.isEmpty && skills.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (jobGroups.isNotEmpty)
            _buildTechSetListView(
              ref,
              title: context
                  .tr(LocaleKeys.interview_proficiency_recommended_jobGroup),
              techSets: jobGroups,
            ),
          if (jobGroups.isNotEmpty && skills.isNotEmpty) const Gap(16),
          if (skills.isNotEmpty)
            _buildTechSetListView(
              ref,
              title: context
                  .tr(LocaleKeys.interview_proficiency_recommended_skill),
              techSets: skills,
            ),
        ],
      ),
    );
  }

  Column _buildTechSetListView(
    WidgetRef ref, {
    required String title,
    required List<TechSetEntity> techSets,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyle.body3.copyWith(color: AppColor.of.gray4),
        ),
        const Gap(12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...techSets.map((e) {
              return TechSetFilledChip(
                item: e,
                onTap: (techSet) {
                  addTechToSelection(ref,
                      techSet: e,
                      scrollController:
                          ref.context.getController<ScrollController>());
                },
              );
            }),
          ],
        ),
        const Gap(12),
      ],
    );
  }
}
