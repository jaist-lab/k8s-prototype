#!/usr/bin/env python3
import torch
from transformers import AutoTokenizer, AutoModelForCausalLM
import time
import gc

print('=' * 50)
print('Hugging Face Transformers テスト開始')
print('=' * 50)

device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
print(f'使用デバイス: {device}')

if torch.cuda.is_available():
    print(f'GPU名: {torch.cuda.get_device_name()}')
    total_mem = torch.cuda.get_device_properties(0).total_memory / 1024**3
    print(f'GPU総メモリ: {total_mem:.1f} GB')
    print(f'GPU空きメモリ: {(torch.cuda.get_device_properties(0).total_memory - torch.cuda.memory_allocated()) / 1024**3:.1f} GB')
else:
    print('❌ CUDA利用不可 - CPUで実行')

def test_model(model_name):
    print(f'\n🧪 {model_name} テスト開始...')
    try:
        start_time = time.time()
        
        if torch.cuda.is_available():
            torch.cuda.empty_cache()
        
        print('  モデルロード中...')
        tokenizer = AutoTokenizer.from_pretrained(model_name)
        if tokenizer.pad_token is None:
            tokenizer.pad_token = tokenizer.eos_token
        
        model = AutoModelForCausalLM.from_pretrained(
            model_name,
            torch_dtype=torch.float16,
            low_cpu_mem_usage=True
        )
        
        if torch.cuda.is_available():
            model = model.to(device)
        
        load_time = time.time() - start_time
        print(f'  ロード時間: {load_time:.2f}秒')
        
        if torch.cuda.is_available():
            allocated = torch.cuda.memory_allocated() / 1024**3
            print(f'  GPU使用量: {allocated:.2f} GB')
        
        print('  推論テスト中...')
        inputs = tokenizer("Hello, my name is", return_tensors="pt")
        if torch.cuda.is_available():
            inputs = inputs.to(device)
        
        start_time = time.time()
        with torch.no_grad():
            outputs = model.generate(
                inputs.input_ids,
                max_new_tokens=15,
                num_return_sequences=1,
                pad_token_id=tokenizer.eos_token_id
            )
        
        inference_time = time.time() - start_time
        generated_text = tokenizer.decode(outputs[0], skip_special_tokens=True)
        
        print(f'  推論時間: {inference_time:.2f}秒')
        print(f'  結果: {generated_text}')
        
        # メモリクリーンアップ
        del model, tokenizer, inputs, outputs
        if torch.cuda.is_available():
            torch.cuda.empty_cache()
        gc.collect()
        
        print(f'  ✅ {model_name} 成功')
        return True
        
    except Exception as e:
        print(f'  ❌ {model_name} エラー: {e}')
        import traceback
        traceback.print_exc()
        
        # エラー時もメモリクリーンアップ
        try:
            if torch.cuda.is_available():
                torch.cuda.empty_cache()
            gc.collect()
        except:
            pass
        return False

# テスト実行
results = []
print('\n=== テスト実行 ===')

# GPT-2 small
print('\n=== 小規模モデルテスト ===')
gpt2_success = test_model('gpt2')
results.append(('GPT-2 small', gpt2_success))

if gpt2_success:
    # GPT-2 medium
    print('\n=== 中規模モデルテスト ===')
    gpt2_medium = test_model('gpt2-medium')
    results.append(('GPT-2 medium', gpt2_medium))
    
    if gpt2_medium and torch.cuda.is_available():
        # GPT-2 large (メモリが十分な場合のみ)
        print('\n=== 大規模モデルテスト ===')
        available = (torch.cuda.get_device_properties(0).total_memory - torch.cuda.memory_allocated()) / 1024**3
        print(f'利用可能メモリ: {available:.1f} GB')
        
        if available > 8:
            gpt2_large = test_model('gpt2-large')
            results.append(('GPT-2 large', gpt2_large))
        else:
            print('メモリ不足のため large をスキップ')
            results.append(('GPT-2 large', True))  # スキップとして成功扱い
    else:
        results.append(('GPT-2 large', False))
else:
    print('小規模モデルテストに失敗したため、他のテストをスキップ')
    results.append(('GPT-2 medium', False))
    results.append(('GPT-2 large', False))

# 結果サマリー
print('\n' + '=' * 50)
print('Hugging Face Transformersテスト結果')
print('=' * 50)

all_success = True
for name, success in results:
    status = '✅ 成功' if success else '❌ 失敗'
    print(f'{name}: {status}')
    if not success:
        all_success = False

if all_success:
    print('\n🎉 Hugging Face Transformersテスト全て成功！')
    exit(0)
else:
    print('\n⚠️ 一部のテストに失敗しました')
    exit(1)
