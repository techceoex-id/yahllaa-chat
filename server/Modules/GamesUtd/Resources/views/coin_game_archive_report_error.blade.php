@extends('panel.document')

@section('title', __('Error - Duplicate Orders Report', [], 'ar'))
@section('doc_lang', 'ar')
@section('doc_dir', 'rtl')

@section('content')
    <x-panel.card :title="__('An error occurred in the report', [], 'ar')" icon="fa fa-exclamation-circle" tone="danger">
        <x-panel.alert tone="danger"><strong>{{ __('Error message:', [], 'ar') }}</strong> {{ $error }}</x-panel.alert>
        <p class="pnl-doc__note"><strong>{{ __('Details:', [], 'ar') }}</strong> {{ __('Please check the database connection and try again', [], 'ar') }}</p>
        <x-slot:foot>
            <x-panel.button variant="primary" onclick="history.back()">{{ __('Go back', [], 'ar') }}</x-panel.button>
        </x-slot:foot>
    </x-panel.card>
@endsection
