import 'package:flutter/material.dart';

/// 시간 조절 — 시간은 위, 큰 버튼 4개는 아래 한 줄. [onAdjust] 에 조절할 분을 전달한다.
/// 약·병원 추가/수정 화면이 같이 쓴다.
class TimeAdjuster extends StatelessWidget {
  static const _coral = Color(0xFFE8896A);
  static const _steps = [(-60, '-1시간'), (-30, '-30분'), (30, '+30분'), (60, '+1시간')];

  final String time;
  final ValueChanged<int> onAdjust;

  const TimeAdjuster({super.key, required this.time, required this.onAdjust});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          time,
          style: const TextStyle(
              fontSize: 34, fontWeight: FontWeight.bold, color: _coral),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, step) in _steps.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Material(
                  color: _coral.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onAdjust(step.$1),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      // 글씨를 크게 설정한 작은 폰에서는 줄여서 한 줄 유지
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          step.$2,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB5573A)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
